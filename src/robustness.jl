"""
    robustness(spec; at = 0)

The robustness of `spec` at time `at`, as a Convex.jl expression in its signals' values (a number
on recorded data). Maximise it for synthesis, minimise it for falsification: Convex.jl's DCP rules
decide whether that is a convex problem, and `normal_form(spec)` shows each subformula's
curvature. Each predicate is checked at the times its signals say decide it (see [`Signal`](@ref)),
so for piecewise-linear signals concave robustness is exact in continuous time.
"""
function robustness(spec::Formula; at::Real = 0)
    root = normal_form(spec)
    signals = unique(s for a in atoms(root) for s in a.holds.signals)
    robustness(root, Bindings(Bindings(), START, at), signals)
end

"""The values chosen so far for the reference times in scope while computing robustness."""
const Bindings = Base.ImmutableDict{ReferenceTime,Real}
value(t::RelativeTime, τs::Bindings) = τs[t.reference] + t.offset   # the number a RelativeTime stands for

# `signals` are all the spec's signals, whose times a quantified τ ranges over. Julia's minimum
# and maximum work on Convex.jl expressions too (through its min and max atoms) and leave a
# single value as it is, so an atom at one time keeps its predicate's curvature.
times(i::Interval, τs, signals) = times(signals, value(i.lo, τs), value(i.hi, τs))

function robustness(n::Atom, τs, signals)
    μ_at(t) = n.holds.μ((s(t) for s in n.holds.signals)...)
    minimum(μ_at, times(n.interval, τs, n.holds.signals))
end
robustness(n::AllOf, τs, signals) = minimum(c -> robustness(c, τs, signals), n.children)
robustness(n::AnyOf, τs, signals) = maximum(c -> robustness(c, τs, signals), n.children)
robustness(n::AtAllTimes, τs, signals) = minimum(
    t -> robustness(n.child, Bindings(τs, n.time, t), signals),
    times(n.window, τs, signals),
)
robustness(n::AtSomeTime, τs, signals) = maximum(
    t -> robustness(n.child, Bindings(τs, n.time, t), signals),
    times(n.window, τs, signals),
)
