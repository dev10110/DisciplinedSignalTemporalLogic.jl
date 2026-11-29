"""
A time that other times are measured from, unknown until robustness tries values for it, like a
loop variable: the time a temporal operator quantifies over, or `START`. Each has a unique name.
"""
struct ReferenceTime
    name::Symbol
end
ReferenceTime() = ReferenceTime(gensym(:τ))   # a fresh, never-repeated name

"""τ₀: the time the spec is evaluated at. Times relative to it are absolute once robustness starts."""
const START = ReferenceTime(:τ₀)

"""`ref_time + offset`: a time written before its reference time has a value."""
struct RelativeTime
    ref_time::ReferenceTime
    offset::Real
end
RelativeTime(ref_time::ReferenceTime) = RelativeTime(ref_time, 0)
Base.:+(τ::RelativeTime, d::Real) = RelativeTime(τ.ref_time, τ.offset + d)
Base.:+(τ::RelativeTime, w::Between) = Interval(τ + w.a, τ + w.b)   # the window w after τ
Base.:(==)(τ::RelativeTime, σ::RelativeTime) =
    τ.ref_time == σ.ref_time && τ.offset == σ.offset   # 1 == 1.0

"""The times from `lo` to `hi`, both included."""
struct Interval
    lo::RelativeTime
    hi::RelativeTime
end

"""A node of the normal form."""
abstract type Node end

"""The predicate holds at every time in `interval`. Under a negation its μ is `Negated`."""
struct Atom <: Node
    holds::Holds
    interval::Interval
end

"""Every child holds (robustness: min of the children)."""
struct AllOf <: Node
    children::Vector{Node}
end

"""Some child holds (robustness: max of the children)."""
struct AnyOf <: Node
    children::Vector{Node}
end

"""`child` holds at some time `ref_time` in `window`; times in `child` are relative to `ref_time`."""
struct AtSomeTime <: Node
    child::Node
    window::Interval
    ref_time::ReferenceTime
end

"""`child` holds at every time `ref_time` in `window`; times in `child` are relative to `ref_time`."""
struct AtAllTimes <: Node
    child::Node
    window::Interval
    ref_time::ReferenceTime
end

children(::Atom) = Node[]
children(n::Union{AllOf,AnyOf}) = n.children
children(n::Union{AtSomeTime,AtAllTimes}) = Node[n.child]
atoms(n::Atom) = [n]
atoms(n::Node) = mapreduce(atoms, vcat, children(n))

"""
    normal_form(spec)

The normalised tree of `spec`, printed with the curvature of each node's robustness. `build`
translates each operator into nodes, folding nested windows into single atoms as it goes.
"""
normal_form(spec::Formula) = build(spec, RelativeTime(START))

# ── build: one node per operator, evaluated at time `now` ────────────────────────────────

build(φ::Holds, now::RelativeTime) = Atom(φ, Interval(now, now))
build(φ::Not, now::RelativeTime) = negate(build(φ.arg, now))
build(φ::And, now::RelativeTime) = AllOf([build(ψ, now) for ψ in φ.args])
build(φ::Or, now::RelativeTime) = AnyOf([build(ψ, now) for ψ in φ.args])
build(φ::Implies, now::RelativeTime) = AnyOf([negate(build(φ.lhs, now)), build(φ.rhs, now)])   # ¬φ ∨ ψ

build(φ::Always, now::RelativeTime) =
    quantify(t -> build(φ.arg, t), at_all_times, now + φ.when)
build(φ::Eventually, now::RelativeTime) =
    quantify(t -> build(φ.arg, t), AtSomeTime, now + φ.when)

# φ U[a,b] ψ: at some switch time in now + [a, b], ψ holds, and φ holds at every time from now up
# to the switch.
build(φ::Until, now::RelativeTime) =
    quantify(AtSomeTime, now + φ.when) do switch
        φ_until_switch = quantify(t -> build(φ.lhs, t), at_all_times, Interval(now, switch))
        AllOf([build(φ.rhs, switch), φ_until_switch])
    end

"""
`body(t)` at all times (`node = at_all_times`) or some time (`node = AtSomeTime`) t in `window`:
a node with a new reference time ranging over the window, or, when the window is a single time,
just `body` there.
"""
function quantify(body, node, window::Interval)
    window.lo == window.hi && return body(window.lo)
    ref_time = ReferenceTime()
    node(body(RelativeTime(ref_time)), window, ref_time)
end

# `AtAllTimes(child, window, ref_time)`, folded away where it can be, which is what makes concave
# robustness exact (every atom then has an explicit interval, so the times checked include each
# sample time in it) and keeps it small:
# - over an Atom: the atom's interval swept across the window, from its start at the window's
#   start to its end at the window's end (G[0,5] G[1,2] μ = μ on [1, 7]);
# - over an AllOf: at all times, all of the children = all of (at all times, each child).
function at_all_times(child::Atom, window::Interval, ref_time::ReferenceTime)
    lo = assign(child.interval.lo, ref_time, window.lo)
    hi = assign(child.interval.hi, ref_time, window.hi)
    Atom(child.holds, Interval(lo, hi))
end
at_all_times(child::AllOf, window::Interval, ref_time::ReferenceTime) =
    AllOf([at_all_times(c, window, ref_time) for c in child.children])
at_all_times(child::Node, window::Interval, ref_time::ReferenceTime) =
    AtAllTimes(child, window, ref_time)

"""
The negation of a tree, by De Morgan: AllOf ↔ AnyOf, AtAllTimes ↔ AtSomeTime, and each predicate
μ turned into −μ. An atom over an interval means μ at all times in it, so its negation is −μ at
some time in it.
"""
function negate(n::Atom)
    negated = Holds(Negated(n.holds.μ), n.holds.signals)
    quantify(t -> Atom(negated, Interval(t, t)), AtSomeTime, n.interval)
end
negate(n::AllOf) = AnyOf(negate.(n.children))
negate(n::AnyOf) = AllOf(negate.(n.children))
negate(n::AtAllTimes) = AtSomeTime(negate(n.child), n.window, n.ref_time)
negate(n::AtSomeTime) = at_all_times(negate(n.child), n.window, n.ref_time)

"""
A time, interval or node with the time `value` given to `ref_time`: every time `ref_time + c`
becomes `value + c`. Robustness gives each quantified time its value this way, as STL's semantics
do, and folding moves an atom's endpoints to its window's ends. A node is rebuilt field by field.
"""
assign(τ::RelativeTime, ref_time::ReferenceTime, value::RelativeTime) =
    τ.ref_time == ref_time ? value + τ.offset : τ
assign(i::Interval, ref_time::ReferenceTime, value::RelativeTime) =
    Interval(assign(i.lo, ref_time, value), assign(i.hi, ref_time, value))
assign(n::Node, ref_time::ReferenceTime, value::RelativeTime) =
    typeof(n)((assign(getfield(n, f), ref_time, value) for f in fieldnames(typeof(n)))...)
assign(children::Vector{Node}, ref_time::ReferenceTime, value::RelativeTime) =
    Node[assign(c, ref_time, value) for c in children]
assign(x::Any, ::ReferenceTime, ::RelativeTime) = x   # predicates and reference times are unchanged
