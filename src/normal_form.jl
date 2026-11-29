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

const MinNode = Union{AllOf,EveryTime}   # robustness is a min over children / times
const MaxNode = Union{AnyOf,SomeTime}    # robustness is a max over children / times
children(::Atom) = Node[]
children(n::Union{AllOf,AnyOf}) = n.children
children(n::Union{SomeTime,EveryTime}) = Node[n.child]
atoms(n::Atom) = [n]
atoms(n::Node) = mapreduce(atoms, vcat, children(n))

"""
    normal_form(spec)

The normalised tree of `spec`, in two passes: `build` translates each operator into nodes,
then `simplify` flattens nested windows and merges what it can.
"""
normal_form(spec::Formula) = simplify(build(spec, Instant(0, 0), 0))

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
    Atom(Holds(negation(n.holds.μ), n.holds.signals), n.when, source)
negate(n::AllOf, source = n.source) = AnyOf(negate.(n.children), source)
negate(n::AnyOf, source = n.source) = AllOf(negate.(n.children), source)
negate(n::EveryTime, source = n.source) =
    SomeTime(n.anchor, n.window, negate(n.child), source)
negate(n::SomeTime, source = n.source) =
    EveryTime(n.anchor, n.window, negate(n.child), source)

# ── simplify: bottom-up, children first ──────────────────────────────────────────────────

simplify(n::Atom) = n
simplify(n::AllOf) = flatten(AllOf, simplify.(n.children), n.source)
simplify(n::AnyOf) = flatten(AnyOf, simplify.(n.children), n.source)
simplify(n::SomeTime) = SomeTime(n.anchor, n.window, simplify(n.child), n.source)
simplify(n::EveryTime) = every_time(n, simplify(n.child))

"""
`EveryTime` node `n` over the (already simplified) `child`, simplified further:

- over an `AllOf`, it distributes: every time, all of the children = all of (every time, each child);
- over an `Atom`, it folds away: the atom holds on its span swept across the window, so each
  endpoint relative to n's τ moves to the matching end of the window (G[0,5] G[1,2] μ = μ on [1, 7]).
"""
every_time(n::EveryTime, child::AllOf) =
    flatten(AllOf, [every_time(n, c) for c in child.children], n.source)
function every_time(n::EveryTime, child::Atom)
    sweep(i::Instant, end_of_window) =
        i.anchor == n.anchor ? shift(end_of_window, i.offset) : i
    span = Span(sweep(child.when.lo, n.window.lo), sweep(child.when.hi, n.window.hi))
    Atom(child.holds, span, n.source)
end
every_time(n::EveryTime, child) = EveryTime(n.anchor, n.window, child, n.source)

"""
`T(children)` (`T` is `AllOf` or `AnyOf`) with children of type `T` spliced in and a single
child returned as is. In an `AllOf`, atoms with the same predicate whose spans overlap are merged.
"""
function flatten(T, children, source)
    flat = Node[]
    for child in children, c in (child isa T ? child.children : (child,))
        T === AllOf ? push_merging!(flat, c) : push!(flat, c)
    end
    length(flat) == 1 ? only(flat) : T(flat, source)
end

"""
Push `n` onto `nodes`, first merging it with an atom of the same predicate whose span is on the
same anchor and overlaps or touches its own (repeatedly, as the union may reach further atoms).
"""
function push_merging!(nodes, n)
    i = findfirst(m -> can_merge(m, n), nodes)
    i === nothing && return push!(nodes, n)
    m = popat!(nodes, i)
    τ = n.when.lo.anchor
    lo = Instant(τ, min(m.when.lo.offset, n.when.lo.offset))
    hi = Instant(τ, max(m.when.hi.offset, n.when.hi.offset))
    push_merging!(nodes, Atom(n.holds, Span(lo, hi), m.source))
end

can_merge(m, n) = false
function can_merge(m::Atom, n::Atom)
    same_predicate = m.holds.μ === n.holds.μ && m.holds.signals == n.holds.signals
    one_anchor = allequal(i.anchor for i in (m.when.lo, m.when.hi, n.when.lo, n.when.hi))
    same_predicate &&
        one_anchor &&
        m.when.lo.offset <= n.when.hi.offset &&
        n.when.lo.offset <= m.when.hi.offset
end
