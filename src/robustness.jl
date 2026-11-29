"""
    robustness(spec; at = 0, M = nothing)

The robustness of `spec` at time `at`, as a Convex.jl expression in its signals' values (a number
on recorded data). Maximise it for synthesis, minimise it for falsification: Convex.jl's DCP rules
decide whether that is a convex problem, and `normal_form(spec)` shows each subformula's
curvature. Each predicate is checked at the times its signals say decide it (see [`AbstractSignal`](@ref)),
so for piecewise-linear signals concave robustness is exact in continuous time.

Given a big-M constant `M`, every choice (an or, an eventually, an until's switch time) picks one
option with binary weights, so the robustness is concave and a mixed-integer solver maximises it
exactly. `M` must exceed how far any option's robustness can fall below the chosen one's.
"""
function robustness(spec::Formula; at::Real = 0, M::Union{Nothing,Real} = nothing)
    root = normal_form(spec)
    signals = unique(s for a in atoms(root) for s in a.holds.signals)
    ρ = robustness(root, at, signals)
    for choice in PreOrderDFS(ρ)
        choice isa Choice && (choice.M = M)
    end
    ρ
end

# `robustness(n, now, signals)`: the robustness of node `n`, whose windows and intervals start at
# the time `now`. An AtSomeTime, AtAllTimes or Until node tries times for its child and evaluates
# the child with now at each of them, as STL's semantics are defined. A quantified time ranges
# over the times of the spec's `signals` in its window. A node that holds when every child does
# takes Julia's minimum, which works on Convex.jl expressions too (through its min atom); one that
# holds when some child does takes `best_of`, a choice. Both leave a single value as it is, so an
# atom at one time keeps its predicate's curvature.
times(w::Between, now::Real, signals) = times(signals, now + w.a, now + w.b)

function robustness(n::Atom, now::Real, signals)
    μ_at(t) = apply(n.holds, s -> s(t))
    minimum(μ_at, times(n.interval, now, n.holds.signals))
end
robustness(n::AllOf, now::Real, signals) =
    minimum(c -> robustness(c, now, signals), n.children)
robustness(n::AnyOf, now::Real, signals) =
    best_of([robustness(c, now, signals) for c in n.children])
robustness(n::AtAllTimes, now::Real, signals) =
    minimum(τ -> robustness(n.child, τ, signals), times(n.window, now, signals))
robustness(n::AtSomeTime, now::Real, signals) =
    best_of([robustness(n.child, τ, signals) for τ in times(n.window, now, signals)])

# Until: the best switch time s in the window, where rhs holds at s and lhs at every time from the
# window's start to s. Those times are the window's times up to s, so the worst lhs over them is
# a running minimum. (`Any[...]`: the running values mix Convex.jl expression types.)
function robustness(n::UntilNode, now::Real, signals)
    switches = times(n.window, now, signals)
    lhs_so_far = accumulate(min, Any[robustness(n.lhs, s, signals) for s in switches])
    rhs = [robustness(n.rhs, s, signals) for s in switches]
    best_of(min.(rhs, lhs_so_far))
end

# Release: at every switch time s, rhs holds at s or lhs at some time from the window's start to s.
function robustness(n::ReleaseNode, now::Real, signals)
    switches = times(n.window, now, signals)
    lhs_so_far = accumulate(best_of, Any[robustness(n.lhs, s, signals) for s in switches])
    rhs = [robustness(n.rhs, s, signals) for s in switches]
    minimum(best_of.(rhs, lhs_so_far))
end
