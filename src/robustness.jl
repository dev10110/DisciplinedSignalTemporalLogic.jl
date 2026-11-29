"""
    robustness(spec; at = 0)

The robustness of `spec` at time `at`, as a Convex.jl expression in its signals' values (a number
on recorded data). Maximise it for synthesis, minimise it for falsification: Convex.jl's DCP rules
decide whether that is a convex problem, and `normal_form(spec)` shows each subformula's
curvature. Each predicate is checked at the times its signals say decide it (see [`Signal`](@ref)),
so for piecewise-linear signals concave robustness is exact in continuous time.
"""
function robustness(spec::Formula; at::Real = 0)
    root = replace(normal_form(spec), START => RelativeTime(START, at))
    signals = unique(s for a in atoms(root) for s in a.holds.signals)
    robustness(root, signals)
end

# Each AtSomeTime or AtAllTimes replaces its ref_time by each value it tries, within its child, so
# every time robustness meets is relative to START: an absolute time, its offset. `signals` are
# all the spec's signals, whose times a quantified time ranges over. Julia's minimum and maximum
# work on Convex.jl expressions too (through its min and max atoms) and leave a single value as
# it is, so an atom at one time keeps its predicate's curvature.
function absolute(τ::RelativeTime)
    τ.ref_time == START || error("time relative to $(τ.ref_time), which has no value yet")
    τ.offset
end
times(i::Interval, signals) = times(signals, absolute(i.lo), absolute(i.hi))

function robustness(n::Atom, signals)
    μ_at(t) = n.holds.μ((s(t) for s in n.holds.signals)...)
    minimum(μ_at, times(n.interval, n.holds.signals))
end
robustness(n::AllOf, signals) = minimum(c -> robustness(c, signals), n.children)
robustness(n::AnyOf, signals) = maximum(c -> robustness(c, signals), n.children)
robustness(n::AtAllTimes, signals) = minimum(
    t -> robustness(replace(n.child, n.ref_time => RelativeTime(START, t)), signals),
    times(n.window, signals),
)
robustness(n::AtSomeTime, signals) = maximum(
    t -> robustness(replace(n.child, n.ref_time => RelativeTime(START, t)), signals),
    times(n.window, signals),
)
