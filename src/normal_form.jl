"""
A time written before its value is known, such as `τ(1) + 1` for τ₁ + 1. τ₀ is the time the spec
is evaluated at, and τₖ (k ≥ 1) the time chosen by the k-th enclosing `SomeTime` or `EveryTime`,
so every time is some τₖ plus an offset.
"""
struct Time
    τ::Int          # which τₖ the time is measured from
    offset::Real
end
"""The time variable τₖ."""
τ(k::Int) = Time(k, 0)
Base.:+(t::Time, d::Real) = Time(t.τ, t.offset + d)
Base.:(==)(t::Time, u::Time) = t.τ == u.τ && t.offset == u.offset   # 1 == 1.0

"""The times from `lo` to `hi`, both included."""
struct Interval
    lo::Time
    hi::Time
end

"""A node of the normal form."""
abstract type Node end

"""The predicate holds at every time in `when`. Under a negation its μ is `Negated`."""
struct Atom <: Node
    holds::Holds
    when::Interval
end

"""Every child holds (robustness: min of the children)."""
struct AllOf <: Node
    children::Vector{Node}
end

"""Some child holds (robustness: max of the children)."""
struct AnyOf <: Node
    children::Vector{Node}
end

"""There is a time τ_τ in `window` at which `child` holds (this node introduces τ_τ)."""
struct SomeTime <: Node
    τ::Int
    window::Interval
    child::Node
end

"""For every time τ_τ in `window`, `child` holds (this node introduces τ_τ)."""
struct EveryTime <: Node
    τ::Int
    window::Interval
    child::Node
end

children(::Atom) = Node[]
children(n::Union{AllOf,AnyOf}) = n.children
children(n::Union{SomeTime,EveryTime}) = Node[n.child]
atoms(n::Atom) = [n]
atoms(n::Node) = mapreduce(atoms, vcat, children(n))

"""
    normal_form(spec)

The normalised tree of `spec`, printed with the curvature of each node's robustness. Built in two
passes: `build` translates each operator into nodes, then `simplify` folds nested windows into single atoms.
"""
normal_form(spec::Formula) = simplify(build(spec, τ(0), 0))

# ── build: one node per operator, evaluated at time `now` under `depth` binders ──────────

build(φ::Holds, now, depth) = Atom(φ, Interval(now, now))
build(φ::Not, now, depth) = negate(build(φ.arg, now, depth))
build(φ::And, now, depth) = AllOf([build(ψ, now, depth) for ψ in φ.args])
build(φ::Or, now, depth) = AnyOf([build(ψ, now, depth) for ψ in φ.args])
build(φ::Implies, now, depth) =    # φ → ψ is ¬φ ∨ ψ
    AnyOf([negate(build(φ.lhs, now, depth)), build(φ.rhs, now, depth)])

# A temporal operator over a single time [a, a] is just a shift to now + a. Otherwise it binds
# a new time variable τ(depth + 1) ranging over [now + a, now + b].
function build(φ::Always, now, depth)
    φ.when.a == φ.when.b && return build(φ.arg, now + φ.when.a, depth)
    EveryTime(
        depth + 1,
        Interval(now + φ.when.a, now + φ.when.b),
        build(φ.arg, τ(depth + 1), depth + 1),
    )
end

function build(φ::Eventually, now, depth)
    φ.when.a == φ.when.b && return build(φ.arg, now + φ.when.a, depth)
    SomeTime(
        depth + 1,
        Interval(now + φ.when.a, now + φ.when.b),
        build(φ.arg, τ(depth + 1), depth + 1),
    )
end

# φ U[a,b] ψ: at some switch time in now + [a, b] ψ holds, and φ holds at every time from now
# up to the switch.
function build(φ::Until, now, depth)
    single_time = φ.when.a == φ.when.b
    if single_time   # the switch time is just now + a
        switch, switch_depth = now + φ.when.a, depth
    else             # the switch time is a new variable ranging over now + [a, b]
        switch, switch_depth = τ(depth + 1), depth + 1
    end
    inner = switch_depth + 1   # the variable ranging over [now, switch]
    ψ_at_switch = build(φ.rhs, switch, switch_depth)
    φ_until_switch = EveryTime(inner, Interval(now, switch), build(φ.lhs, τ(inner), inner))
    both = AllOf([ψ_at_switch, φ_until_switch])
    single_time ? both : SomeTime(depth + 1, Interval(now + φ.when.a, now + φ.when.b), both)
end

"""
The negation of a built (not yet simplified) tree, by De Morgan: AllOf ↔ AnyOf,
EveryTime ↔ SomeTime, and each predicate μ turned into −μ.
"""
negate(n::Atom) = Atom(Holds(Negated(n.holds.μ), n.holds.signals), n.when)
negate(n::AllOf) = AnyOf(negate.(n.children))
negate(n::AnyOf) = AllOf(negate.(n.children))
negate(n::EveryTime) = SomeTime(n.τ, n.window, negate(n.child))
negate(n::SomeTime) = EveryTime(n.τ, n.window, negate(n.child))

# ── simplify: bottom-up, children first ──────────────────────────────────────────────────

simplify(n::Atom) = n
simplify(n::SomeTime) = SomeTime(n.τ, n.window, simplify(n.child))

simplify(n::AllOf) = AllOf(simplify.(n.children))
simplify(n::AnyOf) = AnyOf(simplify.(n.children))

# EveryTime disappears when it can, which is what makes concave robustness exact:
# - over an AllOf it distributes: every time, all of the children = all of (every time, each child);
# - over an Atom it folds away: the atom holds on its span swept across the window, so each
#   endpoint relative to τ moves to the matching end of the window (G[0,5] G[1,2] μ = μ on [1, 7]).
function simplify(n::EveryTime)
    child = simplify(n.child)
    if child isa AllOf
        return simplify(AllOf([EveryTime(n.τ, n.window, c) for c in child.children]))
    elseif child isa Atom
        lo, hi = child.when.lo, child.when.hi
        lo = lo.τ == n.τ ? n.window.lo + lo.offset : lo
        hi = hi.τ == n.τ ? n.window.hi + hi.offset : hi
        return Atom(child.holds, Interval(lo, hi))
    end
    EveryTime(n.τ, n.window, child)
end
