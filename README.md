# DisciplinedSTL.jl

[![Docs](https://img.shields.io/badge/docs-dev-blue.svg)](https://dev10110.github.io/DisciplinedSignalTemporalLogic.jl/dev/)
[![CI](https://github.com/dev10110/DisciplinedSignalTemporalLogic.jl/actions/workflows/CI.yml/badge.svg?branch=main)](https://github.com/dev10110/DisciplinedSignalTemporalLogic.jl/actions/workflows/CI.yml?query=branch%3Amain)

Signal Temporal Logic specs as plain Julia values, whose robustness is a
[Convex.jl](https://github.com/jump-dev/Convex.jl) expression. Maximise it to synthesise signals
that satisfy a spec, or minimise it to falsify one; Convex.jl's DCP rules decide whether that is a
convex problem, and `normal_form` shows which part of the spec decides it.

```julia
using DisciplinedSTL, Convex, Clarabel, LinearAlgebra

pos = Signal(0:0.5:10; dims = 2, name = :pos)     # a piecewise-linear signal to design
acc = Sampled(0:0.5:9.5; dims = 2, name = :acc)   # held over each step

stay_left(p) = 9 - p[1]                           # predicates: plain functions, ≥ 0 when they hold
near_goal(p) = 1 - norm(p - [8, 8], Inf)
spec = Always(0, 10, stay_left.(pos)) ∧ At(6, near_goal.(pos))   # μ.(pos): μ of pos, over time

normal_form(spec)   # the normalised tree, with each node's curvature: here concave

P, U = pos.values, acc.values
dynamics = [P[:, k+1] == P[:, k] + 0.5 * U[:, k] for k in 1:20]
problem = maximize(robustness(spec), [dynamics; pos(0) == [0, 0]; norm(vec(U), Inf) <= 2])
solve!(problem, Clarabel.Optimizer)
problem.optval      # the robustness of the solution
```

Specs that mix requirements with alternatives, such as reaching a goal while avoiding an
obstacle, need discrete choices. Give `robustness` a big-M constant and solve with a
mixed-integer solver, or locally with `ConvexConcave`:

```julia
problem = maximize(robustness(spec; M = 1000), dynamics)
solve!(problem, HiGHS.Optimizer)                     # exact, by branch and bound
solve!(problem, ConvexConcave(Clarabel.Optimizer))   # local, one convex solve per step
```

## Running

```julia
julia> ] dev /path/to/disciplined-stl                # use the package

julia> ] test DisciplinedSTL                         # run the tests
```

The examples have their own environment with the solvers (Julia 1.11 or later):

```sh
julia --project=examples -e 'using Pkg; Pkg.instantiate()'
julia --project=examples examples/reach_and_hold.jl
julia --project=examples examples/stlpy.jl          # stlpy-style benchmarks
```

The [documentation](https://dev10110.github.io/DisciplinedSignalTemporalLogic.jl/dev/) is built
and published by CI on every push to `main`; build it locally with
`julia --project=docs docs/make.jl`. `DESIGN.md` records the
reasoning behind the design.
