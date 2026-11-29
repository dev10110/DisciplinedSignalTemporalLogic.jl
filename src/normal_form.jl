"""A node of the normal form. Every node keeps `source`, the user formula it came from."""
abstract type Node end

"""The predicate holds at every time in `when`. Under a negation its μ is `Negated`."""
struct Atom <: Node
    holds::Holds
    when::Span
    source::Formula
end

"""Every child holds (robustness: min of the children)."""
struct AllOf <: Node
    children::Vector{Node}
    source::Formula
end

"""Some child holds (robustness: max of the children)."""
struct AnyOf <: Node
    children::Vector{Node}
    source::Formula
end

"""There is a time τ in `window` at which `child` holds; `anchor` is τ's number (τ₁, τ₂, …)."""
struct SomeTime <: Node
    anchor::Int
    window::Span
    child::Node
    source::Formula
end

"""For every time τ in `window`, `child` holds; `anchor` is τ's number (τ₁, τ₂, …)."""
struct EveryTime <: Node
    anchor::Int
    window::Span
    child::Node
    source::Formula
end

children(::Atom) = Node[]
children(n::Union{AllOf,AnyOf}) = n.children
children(n::Union{SomeTime,EveryTime}) = Node[n.child]
atoms(n::Atom) = [n]
atoms(n::Node) = mapreduce(atoms, vcat, children(n))

abstract type Direction end
struct Synthesis <: Direction end       # maximise the robustness of the spec
struct Falsification <: Direction end   # minimise it, i.e. maximise the robustness of ¬spec

"""
    normal_form(spec, direction)

The normalised tree whose robustness `direction` maximises: that of `spec` for `Synthesis()`,
and of `¬spec` for `Falsification()` (minimising ρ(φ) is maximising ρ(¬φ) = −ρ(φ)). It prints
with each node's tag. Built in two passes: `build` translates each operator into nodes, then
`simplify` flattens nested windows.
"""
normal_form(spec::Formula, ::Synthesis) = simplify(build(spec, Instant(0, 0), 0))
normal_form(spec::Formula, ::Falsification) = normal_form(¬spec, Synthesis())

# ── build: one node per operator, evaluated at time `now` under `depth` binders ──────────

build(φ::Holds, now, depth) = Atom(φ, Span(now, now), φ)
build(φ::Not, now, depth) = negate(build(φ.arg, now, depth), φ)
build(φ::And, now, depth) = AllOf([build(ψ, now, depth) for ψ in φ.args], φ)
build(φ::Or, now, depth) = AnyOf([build(ψ, now, depth) for ψ in φ.args], φ)
build(φ::Implies, now, depth) =    # φ → ψ is ¬φ ∨ ψ
    AnyOf([negate(build(φ.lhs, now, depth)), build(φ.rhs, now, depth)], φ)

# A temporal operator over a single time [a, a] is just a shift to now + a. Otherwise it binds
# a new time variable τ = Instant(depth + 1, 0) ranging over [now + a, now + b].
function build(φ::Always, now, depth)
    φ.when.a == φ.when.b && return build(φ.arg, shift(now, φ.when.a), depth)
    EveryTime(
        depth + 1,
        window(now, φ.when),
        build(φ.arg, Instant(depth + 1, 0), depth + 1),
        φ,
    )
end

function build(φ::Eventually, now, depth)
    φ.when.a == φ.when.b && return build(φ.arg, shift(now, φ.when.a), depth)
    SomeTime(
        depth + 1,
        window(now, φ.when),
        build(φ.arg, Instant(depth + 1, 0), depth + 1),
        φ,
    )
end

# φ U[a,b] ψ: there is a τ in now + [a, b] at which ψ holds, and φ holds at every σ in [now, τ].
function build(φ::Until, now, depth)
    single_time = φ.when.a == φ.when.b
    τ, τ_depth =
        single_time ? (shift(now, φ.when.a), depth) : (Instant(depth + 1, 0), depth + 1)
    σ = Instant(τ_depth + 1, 0)
    ψ_at_τ = build(φ.rhs, τ, τ_depth)
    φ_until_τ = EveryTime(τ_depth + 1, Span(now, τ), build(φ.lhs, σ, τ_depth + 1), φ)
    both = AllOf([ψ_at_τ, φ_until_τ], φ)
    single_time ? both : SomeTime(depth + 1, window(now, φ.when), both, φ)
end

"""
The negation of a built (not yet simplified) tree, by De Morgan: AllOf ↔ AnyOf,
EveryTime ↔ SomeTime, and each predicate μ turned into −μ. `source` labels the top node.
"""
negate(n::Atom, source = n.source) =
    Atom(Holds(Negated(n.holds.μ), n.holds.signals), n.when, source)
negate(n::AllOf, source = n.source) = AnyOf(negate.(n.children), source)
negate(n::AnyOf, source = n.source) = AllOf(negate.(n.children), source)
negate(n::EveryTime, source = n.source) =
    SomeTime(n.anchor, n.window, negate(n.child), source)
negate(n::SomeTime, source = n.source) =
    EveryTime(n.anchor, n.window, negate(n.child), source)

# ── simplify: bottom-up, children first ──────────────────────────────────────────────────

simplify(n::Atom) = n
simplify(n::SomeTime) = SomeTime(n.anchor, n.window, simplify(n.child), n.source)

# Children of the same kind are spliced in: AllOf(AllOf(a, b), c) is AllOf(a, b, c).
function simplify(n::Union{AllOf,AnyOf})
    same_kind_spliced(c) = c isa typeof(n) ? c.children : [c]
    typeof(n)(mapreduce(same_kind_spliced ∘ simplify, vcat, n.children), n.source)
end

# EveryTime disappears when it can, which is what makes compiled atoms exact:
# - over an AllOf it distributes: every time, all of the children = all of (every time, each child);
# - over an Atom it folds away: the atom holds on its span swept across the window, so each
#   endpoint relative to τ moves to the matching end of the window (G[0,5] G[1,2] μ = μ on [1, 7]).
function simplify(n::EveryTime)
    child = simplify(n.child)
    if child isa AllOf
        return simplify(
            AllOf(
                [EveryTime(n.anchor, n.window, c, n.source) for c in child.children],
                n.source,
            ),
        )
    elseif child isa Atom
        lo, hi = child.when.lo, child.when.hi
        lo = lo.anchor == n.anchor ? shift(n.window.lo, lo.offset) : lo
        hi = hi.anchor == n.anchor ? shift(n.window.hi, hi.offset) : hi
        return Atom(child.holds, Span(lo, hi), n.source)
    end
    EveryTime(n.anchor, n.window, child, n.source)
end
