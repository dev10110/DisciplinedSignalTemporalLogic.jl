"""
    evaluate(spec)

Numeric robustness of `spec` at t = 0; Convex.jl-valued signals are read after a solve.
"""
function Convex.evaluate(spec::Formula)
    root = normal_form(spec)
    cache = IdDict{Signal,Signal}()
    numeric_signals(h) = [get!(() -> numeric(s), cache, s) for s in h.signals]
    grid = sort!(unique(t for a in atoms(root) for s in a.holds.signals for t in s.times))
    robustness(root, Float64[], grid, numeric_signals)
end

# `env[k]` is the time bound to anchor k; quantified times range over the grid inside a span.
times(span::Span, env, grid) =
    checktimes(resolve(span.lo, env), resolve(span.hi, env), grid)

robustness(n::Atom, env, grid, sigs) =
    minimum(g(n.holds, t, sigs(n.holds)) for t in times(n.when, env, grid))
robustness(n::AllOf, env, grid, sigs) =
    minimum(robustness(c, env, grid, sigs) for c in n.children)
robustness(n::AnyOf, env, grid, sigs) =
    maximum(robustness(c, env, grid, sigs) for c in n.children)
robustness(n::EveryTime, env, grid, sigs) =
    minimum(robustness(n.child, [env; τ], grid, sigs) for τ in times(n.window, env, grid))
robustness(n::SomeTime, env, grid, sigs) =
    maximum(robustness(n.child, [env; τ], grid, sigs) for τ in times(n.window, env, grid))
