# DisciplinedSTL.jl

Write any Signal Temporal Logic spec as plain Julia values and get its robustness as a
[Convex.jl](https://github.com/jump-dev/Convex.jl) expression. Maximise it to synthesise signals
that satisfy the spec, or minimise it to falsify the spec. As for any Convex.jl expression, its
curvature decides which is a convex problem, and `normal_form` shows where that curvature comes
from.

## Curvature of robustness

Robustness is nested min and max of predicate values, so Convex.jl's DCP rules apply:

| Construct | Robustness | Curvature |
| --- | --- | --- |
| Predicate μ(x) ≥ 0 | μ(x(t)) | μ's own (affine, concave, convex) |
| `∧`, `Always` | a min | concave when every part is concave or affine |
| `∨`, `Eventually` over a window | a max | convex when every part is convex or affine |
| Any operator over `Between(t, t)` | a time shift | unchanged |

Concave robustness can be maximised (synthesis), convex robustness minimised (falsification).

## Walkthrough

Signals are piecewise linear. Their values are numbers (recorded data) or a Convex.jl expression
(a decision variable). Predicates are plain Julia functions of the signal values. Formulas are combined
with `∧`, `∨`, `¬` and `→` (typed `\wedge`, `\vee`, `\neg`, `\to`).

```@example tour
using DisciplinedSTL
x = Signal(0:4, [0 1 3 2 0]; name = :x)
above1(p) = p[1] - 1
spec = Always(Between(0, 2), Holds(above1, x)) ∧ Eventually(Between(1, 3), Holds(above1, x))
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
own dynamics and costs, with any solver Convex.jl supports; `evaluate(spec)` reads the robustness
of the solved signals:

```julia
using DisciplinedSTL, Convex, Clarabel, LinearAlgebra

P, U = Variable(2, 21), Variable(2, 20)
pos = Signal(0:0.5:10, P; name = :pos)
stay_left(p) = 9 - p[1]
near_goal(p) = 1 - norm(p - [8, 8], Inf)
spec = Always(Between(0, 10), Holds(stay_left, pos)) ∧ Always(Between(6, 6), Holds(near_goal, pos))

ρ = robustness(spec)   # concave
dynamics = [P[:, k+1] == P[:, k] + 0.5 * U[:, k] for k = 1:20]
problem = maximize(ρ, [dynamics; P[:, 1] == [0, 0]; norm(vec(U), Inf) <= 2])
solve!(problem, Clarabel.Optimizer)
evaluate(spec) ≈ problem.optval   # true
```

To falsify a spec whose robustness is convex, `minimize(robustness(spec), constraints)` instead:
a negative optimum is a trajectory that violates it.
