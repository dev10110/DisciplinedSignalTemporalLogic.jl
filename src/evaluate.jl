"""
    evaluate(spec)

Numeric robustness of `spec` at t = 0; Convex.jl-valued signals are read after a solve.
"""
function Convex.evaluate(spec::Formula)
    root = normal_form(spec, Synthesis())
    grid = sort!(unique(t for a in atoms(root) for t in signal_times(a)))
    robustness(root, Float64[], grid)
end

# `env[k]` is the time bound to anchor k; quantified times range over the grid inside a span.
robustness(n::Atom, env, grid) =
    minimum(g(n.holds, t, as_numbers) for t in checktimes(n.when, env, grid))
robustness(n::AllOf, env, grid) = minimum(robustness(c, env, grid) for c in n.children)
robustness(n::AnyOf, env, grid) = maximum(robustness(c, env, grid) for c in n.children)
robustness(n::EveryTime, env, grid) =
    minimum(robustness(n.child, [env; τ], grid) for τ in checktimes(n.window, env, grid))
robustness(n::SomeTime, env, grid) =
    maximum(robustness(n.child, [env; τ], grid) for τ in checktimes(n.window, env, grid))

"""A signal value as numbers: solved Convex.jl values are read out (as a vector, even for p = 1)."""
as_numbers(v) = v isa Convex.AbstractExpr ? vcat(Convex.evaluate(v)) : v
