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
    robustness(root, at, signals)
end

# `robustness(n, now, signals)`: the robustness of node `n`, whose windows and intervals start at
# the time `now`. An AtSomeTime, AtAllTimes or Until node tries times for its child and evaluates
# the child with now at each of them, as STL's semantics are defined. A quantified time ranges
# over the times of the spec's `signals` in its window. Julia's minimum and maximum work on
# Convex.jl expressions too (through its min and max atoms) and leave a single value as it is, so
# an atom at one time keeps its predicate's curvature.
times(w::Between, now::Real, signals) = times(signals, now + w.a, now + w.b)

function robustness(n::Atom, now::Real, signals)
    μ_at(t) = n.holds.μ((s(t) for s in n.holds.signals)...)
    minimum(μ_at, times(n.interval, now, n.holds.signals))
end
robustness(n::AllOf, now::Real, signals) =
    minimum(c -> robustness(c, now, signals), n.children)
robustness(n::AnyOf, now::Real, signals) =
    maximum(c -> robustness(c, now, signals), n.children)
robustness(n::AtAllTimes, now::Real, signals) =
    minimum(τ -> robustness(n.child, τ, signals), times(n.window, now, signals))
robustness(n::AtSomeTime, now::Real, signals) =
    maximum(τ -> robustness(n.child, τ, signals), times(n.window, now, signals))

# Until: the best switch time s, where rhs holds at s and lhs at all times from the window's start to s.
function robustness(n::UntilNode, now::Real, signals)
    function at_switch(s)
        rhs_at_s = robustness(n.rhs, s, signals)
        before_s = Between(n.window.a, max(n.window.a, s - now))   # max: guard against rounding
        lhs_before_s = robustness(at_all_times(n.lhs, before_s), now, signals)
        min(rhs_at_s, lhs_before_s)
    end
    maximum(at_switch, times(n.window, now, signals))
end

# Release: at every switch time s, rhs holds at s or lhs at some time from the window's start to s.
function robustness(n::ReleaseNode, now::Real, signals)
    function at_switch(s)
        rhs_at_s = robustness(n.rhs, s, signals)
        before_s = Between(n.window.a, max(n.window.a, s - now))
        lhs_before_s = robustness(AtSomeTime(n.lhs, before_s), now, signals)
        max(rhs_at_s, lhs_before_s)
    end
    minimum(at_switch, times(n.window, now, signals))
end
