# DisciplinedSTL.jl

Write any Signal Temporal Logic spec as plain Julia values, ask at any time whether it is
*disciplined* (maximising its robustness for synthesis, or minimising it for falsification, is a
convex problem) and compile disciplined specs to [Convex.jl](https://github.com/jump-dev/Convex.jl).
Specs that are not disciplined are reported along with the subformula that breaks the rules.

## The disciplined fragment

| Construct | Synthesis (maximise ρ) | Falsification (minimise ρ) |
| --- | --- | --- |
| Predicate μ(x) ≥ 0 | μ concave | μ convex (affine works for both) |
| `And`, `Always` | Convex | Decomposable |
| `Or`, `Eventually` over a window | MixedInteger | Convex |
| Any operator over `Between(t, t)` | a time shift | a time shift |

## Walkthrough

Signals are piecewise linear. Their values are numbers (recorded data) or a Convex.jl expression
(a decision variable). Predicates are plain Julia functions of the signal values. `∧`, `∨` and `¬`
(typed `\wedge`, `\vee`, `\neg`) are sugar for `And`, `Or` and `Not`.

```@example tour
using DisciplinedSTL
x = Signal(0:4, [0 1 3 2 0]; name = :x)
above1(p) = p[1] - 1
spec = Always(Between(0, 2), Holds(above1, x)) ∧ Eventually(Between(1, 3), Holds(above1, x))
normal_form(spec)
```

`check` tags every node of the normal form for one direction and points at the first offender:

```@example tour
check(spec, Synthesis())
```

```@example tour
check(spec, Falsification())
```

`evaluate` gives the numeric robustness at t = 0:

```@example tour
evaluate(spec)
```

With Latexify loaded, formulas render in textbook notation:

```@example tour
using Latexify
latexify(spec)
```

## Synthesis with Convex.jl

`compile(spec, Synthesis())` returns a robustness variable ρ and constraints. Maximise ρ alongside
your own dynamics and costs, with any solver Convex.jl supports:

```julia
using DisciplinedSTL, Convex, Clarabel, LinearAlgebra

P, U = Variable(2, 21), Variable(2, 20)
pos = Signal(0:0.5:10, P; name = :pos)
stay_left(p) = 9 - p[1]
near_goal(p) = 1 - norm(p - [8, 8], Inf)
spec = And([Always(Between(0, 10), Holds(stay_left, pos)), Always(Between(6, 6), Holds(near_goal, pos))])

ρ, stl = compile(spec, Synthesis())
dynamics = [P[:, k+1] == P[:, k] + 0.5 * U[:, k] for k = 1:20]
solve!(maximize(ρ, [stl; dynamics; P[:, 1] == [0, 0]; norm(vec(U), Inf) <= 2]), Clarabel.Optimizer)
evaluate(spec) ≈ evaluate(ρ)   # true
```
