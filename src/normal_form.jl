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

The normalised tree of `spec`, printed with the curvature of each node's robustness. Built in two
passes: `build` translates each operator into nodes, then `simplify` folds nested windows into single atoms.
"""
normal_form(spec::Formula) = simplify(build(spec, RelativeTime(START)))

# ── build: one node per operator, evaluated at time `now` ────────────────────────────────

build(φ::Holds, now::RelativeTime) = Atom(φ, Interval(now, now))
build(φ::Not, now::RelativeTime) = negate(build(φ.arg, now))
build(φ::And, now::RelativeTime) = AllOf([build(ψ, now) for ψ in φ.args])
build(φ::Or, now::RelativeTime) = AnyOf([build(ψ, now) for ψ in φ.args])
build(φ::Implies, now::RelativeTime) = AnyOf([negate(build(φ.lhs, now)), build(φ.rhs, now)])   # ¬φ ∨ ψ

# A temporal operator over a single time [a, a] is just a shift to now + a. Otherwise it
# introduces a new reference time τ ranging over [now + a, now + b].
function build(φ::Always, now::RelativeTime)
    φ.when.a == φ.when.b && return build(φ.arg, now + φ.when.a)
    ref_time = ReferenceTime()
    child = build(φ.arg, RelativeTime(ref_time))
    AtAllTimes(child, Interval(now + φ.when.a, now + φ.when.b), ref_time)
end

function build(φ::Eventually, now::RelativeTime)
    φ.when.a == φ.when.b && return build(φ.arg, now + φ.when.a)
    ref_time = ReferenceTime()
    child = build(φ.arg, RelativeTime(ref_time))
    AtSomeTime(child, Interval(now + φ.when.a, now + φ.when.b), ref_time)
end

# φ U[a,b] ψ: at some switch time in now + [a, b] ψ holds, and φ holds at every time from now
# up to the switch.
function build(φ::Until, now::RelativeTime)
    single_time = φ.when.a == φ.when.b
    switch_ref = ReferenceTime()                 # the switch time, if it ranges over a window
    switch = single_time ? now + φ.when.a : RelativeTime(switch_ref)
    before_ref = ReferenceTime()                 # ranges over [now, switch]
    ψ_at_switch = build(φ.rhs, switch)
    φ_until_switch = AtAllTimes(
        build(φ.lhs, RelativeTime(before_ref)),
        Interval(now, switch),
        before_ref,
    )
    both = AllOf([ψ_at_switch, φ_until_switch])
    single_time && return both
    AtSomeTime(both, Interval(now + φ.when.a, now + φ.when.b), switch_ref)
end

"""
The negation of a built (not yet simplified) tree, by De Morgan: AllOf ↔ AnyOf,
AtAllTimes ↔ AtSomeTime, and each predicate μ turned into −μ.
"""
negate(n::Atom) = Atom(Holds(Negated(n.holds.μ), n.holds.signals), n.interval)
negate(n::AllOf) = AnyOf(negate.(n.children))
negate(n::AnyOf) = AllOf(negate.(n.children))
negate(n::AtAllTimes) = AtSomeTime(negate(n.child), n.window, n.ref_time)
negate(n::AtSomeTime) = AtAllTimes(negate(n.child), n.window, n.ref_time)

"""
The value `t` assigned to the reference time `ref_time` in a time, interval or node: every time relative to it becomes
absolute (relative to `START`). This is how robustness gives a quantified time its value, as STL's
semantics do. A node is rebuilt field by field.
"""
assign(τ::RelativeTime, ref_time::ReferenceTime, t::Real) =
    τ.ref_time == ref_time ? RelativeTime(START, t + τ.offset) : τ
assign(i::Interval, ref_time::ReferenceTime, t::Real) =
    Interval(assign(i.lo, ref_time, t), assign(i.hi, ref_time, t))
assign(n::Node, ref_time::ReferenceTime, t::Real) =
    typeof(n)((assign(getfield(n, f), ref_time, t) for f in fieldnames(typeof(n)))...)
assign(children::Vector{Node}, ref_time::ReferenceTime, t::Real) =
    Node[assign(c, ref_time, t) for c in children]
assign(x::Any, ::ReferenceTime, ::Real) = x   # predicates and reference times are unchanged

# ── simplify: bottom-up, children first ──────────────────────────────────────────────────

simplify(n::Atom) = n
simplify(n::AtSomeTime) = AtSomeTime(simplify(n.child), n.window, n.ref_time)

simplify(n::AllOf) = AllOf(simplify.(n.children))
simplify(n::AnyOf) = AnyOf(simplify.(n.children))

# AtAllTimes disappears when it can, which is what makes concave robustness exact:
# - over an AllOf it distributes: every time, all of the children = all of (every time, each child);
# - over an Atom it folds away: the atom holds on its span swept across the window, so each
#   endpoint relative to τ moves to the matching end of the window (G[0,5] G[1,2] μ = μ on [1, 7]).
function simplify(n::AtAllTimes)
    child = simplify(n.child)
    if child isa AllOf
        return simplify(
            AllOf([AtAllTimes(c, n.window, n.ref_time) for c in child.children]),
        )
    elseif child isa Atom
        lo, hi = child.interval.lo, child.interval.hi
        lo = lo.ref_time == n.ref_time ? n.window.lo + lo.offset : lo
        hi = hi.ref_time == n.ref_time ? n.window.hi + hi.offset : hi
        return Atom(child.holds, Interval(lo, hi))
    end
    AtAllTimes(child, n.window, n.ref_time)
end
