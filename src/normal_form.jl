# Every time in a normal form is relative to "now": the time its nearest enclosing AtSomeTime,
# AtAllTimes or Until node is trying, or the time the spec is evaluated at. Windows and intervals
# are plain `Between`s, as users write them.

"""A node of the normal form."""
abstract type Node end

"""The predicate holds at every time in `interval` (from now). Under a negation its μ is `Negated`."""
struct Atom <: Node
    holds::Holds
    interval::Between
end

"""Every child holds (robustness: min of the children)."""
struct AllOf <: Node
    children::Vector{Node}
end

"""Some child holds (robustness: max of the children)."""
struct AnyOf <: Node
    children::Vector{Node}
end

"""`child` holds at some time τ in `window` (from now); times in `child` are relative to τ."""
struct AtSomeTime <: Node
    child::Node
    window::Between
end

"""`child` holds at all times τ in `window` (from now); times in `child` are relative to τ."""
struct AtAllTimes <: Node
    child::Node
    window::Between
end

"""
    UntilNode(lhs, rhs, window)

`lhs` until `rhs`, from the window's start: `rhs` holds at some switch time s in `window`, and
`lhs` holds at every time from the window's start up to s. Times in `rhs` are relative to s, and
times in `lhs` to each time before s. Robustness takes the best s.
"""
struct UntilNode <: Node
    lhs::Node
    rhs::Node
    window::Between
end

"""
    ReleaseNode(lhs, rhs, window)

The dual of an `UntilNode`: at every switch time s in `window`, `rhs` holds at s or `lhs` holds
at some time from the window's start up to s. Negating `UntilNode(lhs, rhs, window)` gives
`ReleaseNode(¬lhs, ¬rhs, window)`, and the reverse. Robustness takes the worst s.
"""
struct ReleaseNode <: Node
    lhs::Node
    rhs::Node
    window::Between
end

children(::Atom) = Node[]
children(n::Union{AllOf,AnyOf}) = n.children
children(n::Union{AtSomeTime,AtAllTimes}) = Node[n.child]
children(n::Union{UntilNode,ReleaseNode}) = Node[n.lhs, n.rhs]
atoms(n::Atom) = [n]
atoms(n::Node) = mapreduce(atoms, vcat, children(n))

"""
    normal_form(spec)

The normalised tree of `spec`, printed with the curvature of each node's robustness: one node per
operator, with negations pushed down to predicates and nested windows folded into single atoms.
"""
normal_form(spec::Formula) = _normal_form(spec, 0)

# `_normal_form(φ, offset)`: the tree of φ evaluated at `offset` after now. The offset only grows
# through windows of a single time, such as G[2,2] φ, which are just shifts.

_normal_form(φ::Holds, offset::Real)::Atom = Atom(φ, Between(offset, offset))
_normal_form(φ::Not, offset::Real)::Node = negate(_normal_form(φ.arg, offset))
_normal_form(φ::And, offset::Real)::AllOf = AllOf([_normal_form(ψ, offset) for ψ in φ.args])
_normal_form(φ::Or, offset::Real)::AnyOf = AnyOf([_normal_form(ψ, offset) for ψ in φ.args])

function _normal_form(φ::Implies, offset::Real)::AnyOf   # φ → ψ is ¬φ ∨ ψ
    not_lhs = negate(_normal_form(φ.lhs, offset))
    rhs = _normal_form(φ.rhs, offset)
    AnyOf([not_lhs, rhs])
end

function _normal_form(φ::Always, offset::Real)::Node
    window = offset + φ.when                             # where the chosen time ranges
    φ.when.a == φ.when.b && return _normal_form(φ.arg, window.a)
    child = _normal_form(φ.arg, 0)                       # the operand, at the chosen time
    at_all_times(child, window)
end

function _normal_form(φ::Eventually, offset::Real)::Node
    window = offset + φ.when
    φ.when.a == φ.when.b && return _normal_form(φ.arg, window.a)
    child = _normal_form(φ.arg, 0)
    AtSomeTime(child, window)
end

# lhs U[a,b] rhs: rhs holds at some switch time s in [a, b], and lhs at all times from now up to
# s. Whatever s is, lhs must hold from now to the window's start, a: that part is G[0,a] lhs, an
# ordinary always. The rest, rhs at s and lhs from a up to s, is an `UntilNode`.
function _normal_form(φ::Until, offset::Real)::Node
    a, b = φ.when.a, φ.when.b
    if a == b   # a single switch time: G[0,a] lhs ∧ F[a,a] rhs
        single_switch = Always(Between(0, a), φ.lhs) ∧ Eventually(φ.when, φ.rhs)
        return _normal_form(single_switch, offset)
    end
    lhs = _normal_form(φ.lhs, 0)                         # at each time before the switch
    rhs = _normal_form(φ.rhs, 0)                         # at the switch
    from_window_start = UntilNode(lhs, rhs, offset + φ.when)
    a == 0 && return from_window_start
    before_window = _normal_form(Always(Between(0, a), φ.lhs), offset)
    AllOf([before_window, from_window_start])
end

"""
`child` at all times in `window`, folded away where it can be. This is what makes concave
robustness exact (every atom then has an explicit interval, so the times checked include each
sample time in it) and keeps it small.
"""
function at_all_times(child::Atom, window::Between)::Atom
    # the atom's interval swept across the window: G[0,5] G[1,2] μ = μ on [1, 7]
    swept = Between(window.a + child.interval.a, window.b + child.interval.b)
    Atom(child.holds, swept)
end
at_all_times(child::AllOf, window::Between)::AllOf =   # all of them, at all times
    AllOf([at_all_times(c, window) for c in child.children])
at_all_times(child::Node, window::Between)::AtAllTimes = AtAllTimes(child, window)

"""
The negation of a tree, by De Morgan: AllOf ↔ AnyOf, AtAllTimes ↔ AtSomeTime, UntilNode ↔
ReleaseNode, and each predicate μ turned into −μ. An atom over an interval means μ at all times in
it, so its negation is −μ at some time in it.
"""
function negate(n::Atom)::Node
    negated = Holds(Negated(n.holds.μ), n.holds.signals)
    n.interval.a == n.interval.b && return Atom(negated, n.interval)
    negated_now = Atom(negated, Between(0, 0))
    AtSomeTime(negated_now, n.interval)
end
negate(n::AllOf)::AnyOf = AnyOf(negate.(n.children))
negate(n::AnyOf)::AllOf = AllOf(negate.(n.children))
negate(n::AtAllTimes)::AtSomeTime = AtSomeTime(negate(n.child), n.window)
negate(n::AtSomeTime)::Node = at_all_times(negate(n.child), n.window)
negate(n::UntilNode)::ReleaseNode = ReleaseNode(negate(n.lhs), negate(n.rhs), n.window)
negate(n::ReleaseNode)::UntilNode = UntilNode(negate(n.lhs), negate(n.rhs), n.window)
