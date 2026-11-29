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

The normalised tree of `spec`, printed with the curvature of each node's robustness: one node per
operator, with negations pushed down to predicates and nested windows folded into single atoms.
"""
normal_form(spec::Formula) = _normal_form(spec, RelativeTime(START))

# `_normal_form(φ, now)`: the tree of φ evaluated at the time `now`. The spec is evaluated at τ₀.

_normal_form(φ::Holds, now::RelativeTime) = Atom(φ, Interval(now, now))
_normal_form(φ::Not, now::RelativeTime) = negate(_normal_form(φ.arg, now))
_normal_form(φ::And, now::RelativeTime) = AllOf([_normal_form(ψ, now) for ψ in φ.args])
_normal_form(φ::Or, now::RelativeTime) = AnyOf([_normal_form(ψ, now) for ψ in φ.args])
_normal_form(φ::Implies, now::RelativeTime) =
    AnyOf([negate(_normal_form(φ.lhs, now)), _normal_form(φ.rhs, now)])   # ¬φ ∨ ψ

function _normal_form(φ::Always, now::RelativeTime)::Node
    τ = ReferenceTime()                              # the time G quantifies over
    child = _normal_form(φ.arg, RelativeTime(τ))     # the operand, at τ
    window = now + φ.when                            # where τ ranges
    at_all_times(child, window, τ)
end

function _normal_form(φ::Eventually, now::RelativeTime)::Node
    τ = ReferenceTime()
    child = _normal_form(φ.arg, RelativeTime(τ))
    window = now + φ.when
    at_some_time(child, window, τ)
end

# φ U[a,b] ψ: at some switch time s in now + [a, b], ψ holds at s, and φ holds at all times t
# from now up to s.
function _normal_form(φ::Until, now::RelativeTime)::Node
    s = ReferenceTime()                                       # the switch time
    t = ReferenceTime()                                       # a time before the switch
    switch = RelativeTime(s)
    ψ_at_switch = _normal_form(φ.rhs, switch)
    φ_at_t = _normal_form(φ.lhs, RelativeTime(t))
    φ_until_switch = at_all_times(φ_at_t, Interval(now, switch), t)
    both = AllOf([ψ_at_switch, φ_until_switch])
    at_some_time(both, now + φ.when, s)
end

# The two constructors below build "child at some time / at all times τ in window", where times in
# `child` are relative to τ. A window of a single time needs no node: the child is just shifted
# there. Otherwise `at_some_time` gives an `AtSomeTime`, and `at_all_times` folds away where it can,
# which is what makes concave robustness exact (every atom then has an explicit interval, so the
# times checked include each sample time in it) and keeps it small.

"""`child` at some time τ in `window`: an `AtSomeTime`, or `child` at that time if it is one time."""
function at_some_time(child::Node, window::Interval, τ::ReferenceTime)::Node
    window.lo == window.hi && return replace(child, τ => window.lo)
    AtSomeTime(child, window, τ)
end

"""An atom at all times τ in `window`: its interval swept across the window (G[0,5] G[1,2] μ = μ on [1, 7])."""
function at_all_times(child::Atom, window::Interval, τ::ReferenceTime)::Atom
    lo = replace(child.interval.lo, τ => window.lo)   # its start at the window's start
    hi = replace(child.interval.hi, τ => window.hi)   # its end at the window's end
    Atom(child.holds, Interval(lo, hi))
end

"""All of the children at all times = all of (each child at all times)."""
at_all_times(child::AllOf, window::Interval, τ::ReferenceTime)::AllOf =
    AllOf([at_all_times(c, window, τ) for c in child.children])

"""Any other child at all times τ in `window`: an `AtAllTimes`, or `child` at that time if it is one time."""
function at_all_times(child::Node, window::Interval, τ::ReferenceTime)::Node
    window.lo == window.hi && return replace(child, τ => window.lo)
    AtAllTimes(child, window, τ)
end

"""
The negation of a tree, by De Morgan: AllOf ↔ AnyOf, AtAllTimes ↔ AtSomeTime, and each predicate
μ turned into −μ. An atom over an interval means μ at all times in it, so its negation is −μ at
some time in it.
"""
function negate(n::Atom)::Node
    τ = ReferenceTime()
    negated_holds = Holds(Negated(n.holds.μ), n.holds.signals)
    negated_at_τ = Atom(negated_holds, Interval(RelativeTime(τ), RelativeTime(τ)))
    at_some_time(negated_at_τ, n.interval, τ)                 # −μ at some time in the interval
end
negate(n::AllOf)::AnyOf = AnyOf(negate.(n.children))
negate(n::AnyOf)::AllOf = AllOf(negate.(n.children))
negate(n::AtAllTimes)::Node = at_some_time(negate(n.child), n.window, n.ref_time)
negate(n::AtSomeTime)::Node = at_all_times(negate(n.child), n.window, n.ref_time)

"""A replacement `ref_time => value`: the reference time `ref_time` takes the time `value`."""
const TimeReplacement = Pair{ReferenceTime,RelativeTime}

"""
    replace(x, ref_time => value)

The time, interval or node `x` with every time `ref_time + c` replaced by `value + c`. Robustness
gives each quantified time its value this way (`ref_time => 2` turns "τ₁ + 1" into 3), as STL's
semantics do, and folding moves an atom's endpoints to its window's ends.
"""
Base.replace(τ::RelativeTime, (ref_time, value)::TimeReplacement)::RelativeTime =
    τ.ref_time == ref_time ? value + τ.offset : τ
Base.replace(i::Interval, r::TimeReplacement)::Interval =
    Interval(replace(i.lo, r), replace(i.hi, r))
Base.replace(n::Atom, r::TimeReplacement)::Atom = Atom(n.holds, replace(n.interval, r))
Base.replace(n::AllOf, r::TimeReplacement)::AllOf =
    AllOf([replace(c, r) for c in n.children])
Base.replace(n::AnyOf, r::TimeReplacement)::AnyOf =
    AnyOf([replace(c, r) for c in n.children])
Base.replace(n::AtSomeTime, r::TimeReplacement)::AtSomeTime =
    AtSomeTime(replace(n.child, r), replace(n.window, r), n.ref_time)
Base.replace(n::AtAllTimes, r::TimeReplacement)::AtAllTimes =
    AtAllTimes(replace(n.child, r), replace(n.window, r), n.ref_time)
