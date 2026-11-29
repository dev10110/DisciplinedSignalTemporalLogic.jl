"""
The time τ_var + offset. τ₀ is the time the spec is evaluated at, and τₖ (k ≥ 1) the time chosen
by the k-th enclosing `SomeTime` or `EveryTime`, so every time is relative to some variable.
"""
struct Instant
    var::Int
    offset::Real
end
Base.:+(i::Instant, d::Real) = Instant(i.var, i.offset + d)
Base.:(==)(i::Instant, j::Instant) = i.var == j.var && i.offset == j.offset   # 1 == 1.0

"""The times from `lo` to `hi`, both included."""
struct Span
    lo::Instant
    hi::Instant
end

"""A node of the normal form."""
abstract type Node end

"""The predicate holds at every time in `when`. Under a negation its μ is `Negated`."""
struct Atom <: Node
    holds::Holds
    when::Span
end

"""Every child holds (robustness: min of the children)."""
struct AllOf <: Node
    children::Vector{Node}
end

"""Some child holds (robustness: max of the children)."""
struct AnyOf <: Node
    children::Vector{Node}
end

"""There is a time τ_var in `window` at which `child` holds."""
struct SomeTime <: Node
    var::Int
    window::Span
    child::Node
end

"""For every time τ_var in `window`, `child` holds."""
struct EveryTime <: Node
    var::Int
    window::Span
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
normal_form(spec::Formula) = simplify(build(spec, Instant(0, 0), 0))

# ── build: one node per operator, evaluated at time `now` under `depth` binders ──────────

build(φ::Holds, now, depth) = Atom(φ, Span(now, now))
build(φ::Not, now, depth) = negate(build(φ.arg, now, depth))
build(φ::And, now, depth) = AllOf([build(ψ, now, depth) for ψ in φ.args])
build(φ::Or, now, depth) = AnyOf([build(ψ, now, depth) for ψ in φ.args])
build(φ::Implies, now, depth) =    # φ → ψ is ¬φ ∨ ψ
    AnyOf([negate(build(φ.lhs, now, depth)), build(φ.rhs, now, depth)])

# A temporal operator over a single time [a, a] is just a shift to now + a. Otherwise it binds
# a new time variable τ = Instant(depth + 1, 0) ranging over [now + a, now + b].
function build(φ::Always, now, depth)
    φ.when.a == φ.when.b && return build(φ.arg, now + φ.when.a, depth)
    EveryTime(
        depth + 1,
        Span(now + φ.when.a, now + φ.when.b),
        build(φ.arg, Instant(depth + 1, 0), depth + 1),
    )
end

function build(φ::Eventually, now, depth)
    φ.when.a == φ.when.b && return build(φ.arg, now + φ.when.a, depth)
    SomeTime(
        depth + 1,
        Span(now + φ.when.a, now + φ.when.b),
        build(φ.arg, Instant(depth + 1, 0), depth + 1),
    )
end

# φ U[a,b] ψ: there is a τ in now + [a, b] at which ψ holds, and φ holds at every σ in [now, τ].
function build(φ::Until, now, depth)
    single_time = φ.when.a == φ.when.b
    if single_time   # τ is just now + a
        τ, τ_depth = now + φ.when.a, depth
    else             # τ is a new variable ranging over now + [a, b]
        τ, τ_depth = Instant(depth + 1, 0), depth + 1
    end
    σ = Instant(τ_depth + 1, 0)
    ψ_at_τ = build(φ.rhs, τ, τ_depth)
    φ_until_τ = EveryTime(τ_depth + 1, Span(now, τ), build(φ.lhs, σ, τ_depth + 1))
    both = AllOf([ψ_at_τ, φ_until_τ])
    single_time ? both : SomeTime(depth + 1, Span(now + φ.when.a, now + φ.when.b), both)
end

"""
The negation of a built (not yet simplified) tree, by De Morgan: AllOf ↔ AnyOf,
EveryTime ↔ SomeTime, and each predicate μ turned into −μ.
"""
negate(n::Atom) = Atom(Holds(Negated(n.holds.μ), n.holds.signals), n.when)
negate(n::AllOf) = AnyOf(negate.(n.children))
negate(n::AnyOf) = AllOf(negate.(n.children))
negate(n::EveryTime) = SomeTime(n.var, n.window, negate(n.child))
negate(n::SomeTime) = EveryTime(n.var, n.window, negate(n.child))

# ── simplify: bottom-up, children first ──────────────────────────────────────────────────

simplify(n::Atom) = n
simplify(n::SomeTime) = SomeTime(n.var, n.window, simplify(n.child))

simplify(n::AllOf) = AllOf(simplify.(n.children))
simplify(n::AnyOf) = AnyOf(simplify.(n.children))

# EveryTime disappears when it can, which is what makes concave robustness exact:
# - over an AllOf it distributes: every time, all of the children = all of (every time, each child);
# - over an Atom it folds away: the atom holds on its span swept across the window, so each
#   endpoint relative to τ moves to the matching end of the window (G[0,5] G[1,2] μ = μ on [1, 7]).
function simplify(n::EveryTime)
    child = simplify(n.child)
    if child isa AllOf
        return simplify(AllOf([EveryTime(n.var, n.window, c) for c in child.children]))
    elseif child isa Atom
        lo, hi = child.when.lo, child.when.hi
        lo = lo.var == n.var ? n.window.lo + lo.offset : lo
        hi = hi.var == n.var ? n.window.hi + hi.offset : hi
        return Atom(child.holds, Span(lo, hi))
    end
    EveryTime(n.var, n.window, child)
end
