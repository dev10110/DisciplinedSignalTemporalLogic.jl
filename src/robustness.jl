"""
    robustness(spec)

The robustness of `spec` at t = 0, as a Convex.jl expression in its signals' values (a number on
recorded data). Maximise it for synthesis, minimise it for falsification: Convex.jl's DCP rules
decide whether that is a convex problem, and `normal_form(spec)` shows each subformula's
curvature. Concave robustness is exact: each atom is checked at its endpoints and at every
sample time between them, where a concave predicate of piecewise-linear signals is smallest.
"""
function robustness(spec::Formula)
    root = normal_form(spec)
    grid = sort!(unique(t for a in atoms(root) for s in a.holds.signals for t in s.times))
    robustness(root, Float64[], grid)
end

"""
The times in `span` at which robustness is evaluated: its endpoints and every sample time in `grid`
between them. `env[k]` is the time bound to anchor k (anchor 0 is absolute time).
"""
function times_in(span::Span, env, grid)
    time(i::Instant) = (i.anchor == 0 ? 0.0 : env[i.anchor]) + i.offset
    lo, hi = time(span.lo), time(span.hi)
    unique!(sort!([lo; filter(t -> lo < t < hi, grid); hi]))
end

# `env[k]` is the time bound to anchor k; quantified times range over the sample times in a span.
# Julia's minimum and maximum work on Convex.jl expressions too (through its min and max atoms),
# and leave a single value as it is, so an atom at one time keeps its predicate's curvature.
function robustness(n::Atom, env, grid)
    value(t) = n.holds.μ((s(t) for s in n.holds.signals)...)
    minimum(value, times_in(n.when, env, grid))
end
robustness(n::AllOf, env, grid) = minimum(c -> robustness(c, env, grid), n.children)
robustness(n::AnyOf, env, grid) = maximum(c -> robustness(c, env, grid), n.children)
robustness(n::EveryTime, env, grid) =
    minimum(τ -> robustness(n.child, [env; τ], grid), times_in(n.window, env, grid))
robustness(n::SomeTime, env, grid) =
    maximum(τ -> robustness(n.child, [env; τ], grid), times_in(n.window, env, grid))
