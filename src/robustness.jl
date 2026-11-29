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
    robustness(root, [at], signals)
end

# `env[k + 1]` is the time chosen for τₖ (env[1] is τ₀, when the spec is evaluated), and `signals`
# are all the spec's signals, whose times a quantified τ ranges over. Julia's minimum and maximum
# work on Convex.jl expressions too (through its min and max atoms) and leave a single value as
# it is, so an atom at one time keeps its predicate's curvature.
time(i::Instant, env) = env[i.var+1] + i.offset
times(span::Span, env, signals) = times(signals, time(span.lo, env), time(span.hi, env))

function robustness(n::Atom, env, signals)
    value(t) = n.holds.μ((s(t) for s in n.holds.signals)...)
    minimum(value, times(n.when, env, n.holds.signals))
end
robustness(n::AllOf, env, signals) = minimum(c -> robustness(c, env, signals), n.children)
robustness(n::AnyOf, env, signals) = maximum(c -> robustness(c, env, signals), n.children)
robustness(n::EveryTime, env, signals) =
    minimum(τ -> robustness(n.child, [env; τ], signals), times(n.window, env, signals))
robustness(n::SomeTime, env, signals) =
    maximum(τ -> robustness(n.child, [env; τ], signals), times(n.window, env, signals))
