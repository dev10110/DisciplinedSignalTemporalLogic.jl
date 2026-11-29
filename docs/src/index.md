# DisciplinedSTL.jl

Write any Signal Temporal Logic spec as plain Julia values and get its robustness as a
[Convex.jl](https://github.com/jump-dev/Convex.jl) expression. Maximise it to synthesise signals
that satisfy the spec, or minimise it to falsify the spec. As for any Convex.jl expression, its
curvature decides which is a convex problem, and `normal_form` shows where that curvature comes
from.

New to STL? The [Tutorial](tutorial.md) walks through a reach-and-avoid problem, convex and not,
and [a two-robot patrol](patrol.md) shows a specification that would be hard to write as an
optimal control problem by hand.

## Curvature of robustness

Robustness is nested min and max of predicate values, so Convex.jl's DCP rules apply:

| Construct | Robustness | Curvature |
| --- | --- | --- |
| Predicate μ(x) ≥ 0 | μ(x(t)) | μ's own (affine, concave, convex) |
| `∧`, `Always` | a min | concave when every part is concave or affine |
| `∨`, `Eventually` over a window | a max | convex when every part is convex or affine |
| `At(t, φ)`, or any operator over a window `t, t` | a time shift | unchanged |

Concave robustness can be maximised (synthesis), convex robustness minimised (falsification).

## Walkthrough

A signal's values are numbers (recorded data) or a Convex.jl expression (a decision variable):
a vector for a scalar signal, or a p × K matrix for a signal in ℝᵖ. `Signal` interpolates
linearly between samples (continuous time); `Sampled` is discrete time, where only the samples
count.

A predicate is a plain Julia function of signal values, and applying it to a signal with a dot,
`μ.(x)`, gives the formula μ(x(t)) ≥ 0. Further arguments are passed as they are, so a
predicate's parameters are arguments too: `above.(x, 1)`. Temporal operators take a window of
times after now, `Always(a, b, φ)`, `Eventually(a, b, φ)`, `Until(a, b, φ, ψ)`, or a single time,
`At(t, φ)`. Formulas are combined with `∧`, `∨`, `¬` and `→` (typed `\wedge`, `\vee`, `\neg`,
`\to`), and are plain values, so subformulas can be named.

```@example tour
using DisciplinedSTL
x = Signal(0:4, [0, 1, 3, 2, 0]; name = :x)   # a scalar signal
above(x, level) = x - level
stays_up = Always(0, 2, above.(x, 1))
gets_up = Eventually(1, 3, above.(x, 1))
spec = stays_up ∧ gets_up
normal_form(spec)
```

The normal form shows the curvature of each node's robustness: here a min over a max, which is
neither concave nor convex. On recorded data, `robustness` is a number:

```@example tour
robustness(spec)
```

With Latexify loaded, formulas render in textbook notation:

```@example tour
using Latexify
latexify(spec)
```

## Synthesis and falsification with Convex.jl

`robustness(spec)` is a Convex.jl expression in the signals' variables. Maximise it alongside your
own dynamics and costs, with any solver Convex.jl supports:

```julia
using DisciplinedSTL, Convex, Clarabel, LinearAlgebra

pos = Signal(0:0.5:10; dims = 2, name = :pos)   # its values: a new 2 × 21 variable
acc = Sampled(0:0.5:9.5; dims = 2, name = :acc)   # held over each step
stay_left(p) = 9 - p[1]
near_goal(p) = 1 - norm(p - [8, 8], Inf)
spec = Always(0, 10, stay_left.(pos)) ∧ At(6, near_goal.(pos))

ρ = robustness(spec)   # concave
P, U = pos.values, acc.values   # their samples, one per column
dynamics = [P[:, k+1] == P[:, k] + 0.5 * U[:, k] for k = 1:20]
problem = maximize(ρ, [dynamics; pos(0) == [0, 0]; norm(vec(U), Inf) <= 2])
solve!(problem, Clarabel.Optimizer)
problem.optval        # robustness of the solution; evaluate(ρ) gives the same
```

To falsify a spec whose robustness is convex, `minimize(robustness(spec), constraints)` instead:
a negative optimum is a trajectory that violates it.

## Choices: specs that are neither

Most specs mix requirements with alternatives, such as reaching a goal at some time while always
avoiding an obstacle, written as the `∨` of the half-planes outside it. Their robustness is a
max under a min, neither concave nor convex. Each max is a *choice* of one option. Give
`robustness` a big-M constant and it makes each choice with binary weights, and any
mixed-integer solver maximises the result:

```julia
using HiGHS
problem = maximize(robustness(spec; M = 1000), constraints)
solve!(problem, HiGHS.Optimizer)                     # exact: Gurobi, SCIP; Pajarito if conic
solve!(problem, ConvexConcave(Clarabel.Optimizer))   # local: any convex solver; scales further
```

A mixed-integer solver finds the best solution by branch and bound. `ConvexConcave` solves the
relaxation, then repeatedly fixes each choice to its best option and re-solves: one convex solve
per step, but it can stop at a local best. `M` must exceed how far any option's robustness can fall
below the chosen one's. Such robustness only maximises, so to falsify a spec, maximise the
robustness of its negation. Afterwards `evaluate(ρ)` is the true robustness of the solution.
`examples/stlpy.jl` solves stlpy-style benchmarks (reach-avoid, either-or, narrow passage,
multi-target, a door puzzle) this way.

Formulas built by code, such as being inside a rectangle, are ordinary functions, and many
formulas join at once with `∧(φs...)` or `∨(φs...)`:

```julia
right_of(p, x) = p[1] - x;  left_of(p, x) = x - p[1]
above(p, y) = p[2] - y;     below(p, y) = y - p[2]
inside(pos, (x0, x1, y0, y1)) =
    ∧(right_of.(pos, x0), left_of.(pos, x1), above.(pos, y0), below.(pos, y1))
```

Make predicates named functions with their parameters as arguments, as here, rather than
closures: the normal form then prints each atom as its call, such as `right_of(pos, 7)`.

!!! note
    Write a one-dimensional signal as a scalar signal (a vector of values, e.g. `Variable(K)`)
    and its predicates on the scalar, `x - 1` rather than `p[1] - 1`. Convex.jl's `evaluate`
    currently fails on an expression that indexes a one-element value, such as `p[1]` on a
    1 × K signal, so `evaluate(ρ)` would throw there (`problem.optval` still works).
