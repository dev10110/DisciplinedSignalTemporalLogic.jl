"""
    robustness(spec)

The robustness of `spec` at t = 0, as a Convex.jl expression in its signals' values (a number on
recorded data). Maximise it for synthesis, minimise it for falsification: Convex.jl's DCP rules
decide whether that is a convex problem, and `normal_form(spec)` shows each subformula's
curvature. Concave robustness is exact: each atom is checked at its endpoints and at every
breakpoint between them, where a concave predicate of piecewise-linear signals is smallest.
"""
robustness(spec::Formula) = robustness(spec, identity)

"""
    evaluate(spec)

Numeric robustness of `spec` at t = 0; Convex.jl-valued signals are read after a solve.
"""
Convex.evaluate(spec::Formula) = robustness(spec, as_numbers)

# `read` maps each signal value x(t) before the predicate sees it: `identity` keeps Convex.jl
# expressions, `as_numbers` reads solved values out.
function robustness(spec::Formula, read)
    root = normal_form(spec)
    grid = sort!(unique(t for a in atoms(root) for s in a.holds.signals for t in s.times))
    robustness(root, Float64[], grid, read)
end

# `env[k]` is the time bound to anchor k; quantified times range over the grid inside a span.
robustness(n::Atom, env, grid, read) =
    smallest([g(n.holds, t, read) for t in checktimes(n.when, env, grid)])
robustness(n::AllOf, env, grid, read) =
    smallest([robustness(c, env, grid, read) for c in n.children])
robustness(n::AnyOf, env, grid, read) =
    largest([robustness(c, env, grid, read) for c in n.children])
robustness(n::EveryTime, env, grid, read) = smallest([
    robustness(n.child, [env; τ], grid, read) for τ in checktimes(n.window, env, grid)
])
robustness(n::SomeTime, env, grid, read) = largest([
    robustness(n.child, [env; τ], grid, read) for τ in checktimes(n.window, env, grid)
])

# Min and max of numbers or Convex.jl expressions; a single value is kept as is, so that its
# curvature (e.g. affine) is not weakened by a one-element min.
smallest(xs) = length(xs) == 1 ? only(xs) : minimum(vcat(xs...))
largest(xs) = length(xs) == 1 ? only(xs) : maximum(vcat(xs...))

"""Value of the predicate at time `t`, with each signal's value at `t` passed through `read`."""
g(h::Holds, t, read) = h.μ((read(s(t)) for s in h.signals)...)

"""A signal value as numbers: solved Convex.jl values are read out (as a vector, even for p = 1)."""
as_numbers(v) = v isa Convex.AbstractExpr ? vcat(Convex.evaluate(v)) : v
