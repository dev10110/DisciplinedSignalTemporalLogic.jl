# Tutorial: reach and avoid

A point mass moves in the plane and must reach a goal region while staying clear of an obstacle.
This tutorial writes that task in Signal Temporal Logic (STL), turns it into an optimal control
problem, and shows which parts of it are convex, which are not, and how to solve both.

## The system

The point mass is a discrete-time double integrator: position `p`, velocity `v`, and a bounded
acceleration `u` as the input, over 15 steps from rest at `(1, 1)`. Each trajectory is a *signal*,
a Convex.jl variable with one column per time step; `pos(t)` is the position at time `t`.

```@example tutorial
using DisciplinedSTL, Convex, Clarabel, HiGHS, LinearAlgebra

T = 15
function double_integrator()
    pos = Sampled(0:T; dims = 2, name = :pos)     # discrete time: steps 0, 1, …, T
    vel = Sampled(0:T; dims = 2, name = :vel)
    acc = Sampled(0:T-1; dims = 2, name = :acc)   # the input, held over each step
    P, V, U = pos.values, vel.values, acc.values  # 2 × (T + 1) and 2 × T variables
    dynamics = [
        [P[:, k+1] == P[:, k] + V[:, k] for k = 1:T]
        [V[:, k+1] == V[:, k] + U[:, k] for k = 1:T]
        pos(0) == [1, 1]
        vel(0) == [0, 0]
        norm(vec(U), Inf) <= 0.5
    ]
    pos, dynamics
end
nothing # hide
```

## Writing the task in STL

STL builds requirements on signals from three ingredients:

- **Predicates**, conditions on the state at one time, written as a function that is ≥ 0 exactly
  when the condition holds. Being right of the line x = 7 is `right_of(p, 7) ≥ 0`, with
  `right_of(p, x) = p[1] - x`. Applying a predicate to a signal with a dot, `right_of.(pos, 7)`,
  makes it a formula about the signal.
- **Connectives**: and `∧`, or `∨`, not `¬`.
- **Temporal operators**: `Always(a, b, φ)` requires φ at every time from `a` to `b`, and
  `Eventually(a, b, φ)` at some time in that window.

Being inside a box is being on the inner side of each of its four faces:

```@example tutorial
right_of(p, x) = p[1] - x
left_of(p, x) = x - p[1]
above(p, y) = p[2] - y
below(p, y) = y - p[2]
inside(pos, (x0, x1, y0, y1)) =
    ∧(right_of.(pos, x0), left_of.(pos, x1), above.(pos, y0), below.(pos, y1))

GOAL, OBSTACLE = (7, 9, 7, 9), (3, 6, 2, 6)
nothing # hide
```

Every STL formula has a **robustness**: a number that is positive when the signal satisfies the
formula and negative when it violates it, with its size the margin. A predicate's robustness is
its value; `∧` and `Always` take the minimum over their parts and times, `∨` and `Eventually` the
maximum. For `inside`, the robustness is the distance to the nearest face: positive inside the box,
negative outside.

Maximising robustness subject to the dynamics finds the trajectory that satisfies the task with
the largest margin. `robustness(spec)` returns it as a Convex.jl expression, so that is an
ordinary Convex.jl problem.

## A convex task: reach the goal

First, ask only to be in the goal from time 10 to the end:

```@example tutorial
pos, dynamics = double_integrator()
reach = Always(10, T, inside(pos, GOAL))
normal_form(reach)
```

`normal_form` shows the structure of the formula and, in the right-hand column, the curvature of
each part's robustness. Every face is affine in the position, and a minimum of affine functions
is concave, so maximising the robustness is a convex problem, here a linear program:

```@example tutorial
problem = maximize(robustness(reach), dynamics)
solve!(problem, Clarabel.Optimizer; silent = true)
round(problem.optval; digits = 3)
```

A robustness of 1 is the best possible: the trajectory is in the middle of the 2 × 2 goal from
time 10 on. Animating it with a small helper, one frame per time step:

```@example tutorial
using Plots
box((x0, x1, y0, y1)) = Shape([x0, x1, x1, x0], [y0, y0, y1, y1])
function animate_path(pos, file; title)
    P = evaluate(pos.values)
    animation = @animate for k in [0:T; fill(T, 6)]   # hold the last frame before looping
        plot(box(GOAL); color = :green, alpha = 0.3, label = "goal")
        plot!(box(OBSTACLE); color = :red, alpha = 0.3, label = "obstacle")
        plot!(P[1, 1:k+1], P[2, 1:k+1]; color = :royalblue, marker = :circle, label = "trajectory")
        plot!(; title = "$title, t = $k", aspect_ratio = :equal, xlims = (0, 10), ylims = (0, 10))
    end
    gif(animation, file; fps = 4, show_msg = false)
end
animate_path(pos, "reach.gif"; title = "Reach the goal")
nothing # hide
```

![](reach.gif)

Nothing asked the trajectory to avoid the obstacle, so it goes straight through it.

## A non-convex task: reach and avoid

Staying out of the obstacle at all times is `¬inside` under an `Always`:

```@example tutorial
pos, dynamics = double_integrator()
reach_avoid = Always(10, T, inside(pos, GOAL)) ∧ Always(0, T, ¬inside(pos, OBSTACLE))
normal_form(reach_avoid)
```

The negation turns the four faces into an `AnyOf`: to be outside the box, it is enough to be
beyond *one* face. That is a maximum, which is convex, and the `Always` takes a minimum of those
maxima over time, which is neither concave nor convex. The tree marks this node `NotDcp`.
Convex.jl checks curvature before solving, so it refuses the problem rather than return a wrong
answer:

```@example tutorial
problem = maximize(robustness(reach_avoid), dynamics)
try
    solve!(problem, Clarabel.Optimizer; silent = true)
catch err
    showerror(stdout, err)
end
```

The difficulty is genuine: at every time step the trajectory has to *choose* which side of the
obstacle to be on, and no single convex problem makes that choice.

## Solving with choices

Each `∨` and `Eventually` in a formula is such a choice. Given a constant `M`, `robustness` makes
each choice with binary variables, using the standard big-M encoding, and a mixed-integer solver
then searches over them exactly:

```@example tutorial
problem = maximize(robustness(reach_avoid; M = 100), dynamics)
solve!(problem, HiGHS.Optimizer; silent = true)
round(problem.optval; digits = 3)
```

`M` must exceed how far apart the robustness of the options can be; positions within a few tens
of units make 100 safe. The trajectory now goes around the obstacle, keeping a margin of 1 from
it, while still reaching the middle of the goal:

```@example tutorial
animate_path(pos, "reach_avoid.gif"; title = "Reach and avoid")
nothing # hide
```

![](reach_avoid.gif)

The number of binary variables grows with the horizon and the number of choices, and so can the
solve time. `ConvexConcave` instead makes the choices locally, with only a convex solver: it
solves a relaxation, fixes each choice to its best option, and repeats. Each step is one convex
solve, so it scales further, but it can stop at a poor local solution, as it does here:

```@example tutorial
solve!(problem, ConvexConcave(Clarabel.Optimizer); silent = true)
round(problem.optval; digits = 3)
```

## Checking a trajectory

On recorded data the signal values are numbers, and `robustness` is a number too: this is how a
spec is monitored. Recording the trajectory from the convex task and checking it against the full
reach-and-avoid spec gives a negative robustness, how far inside the obstacle it goes at its worst:

```@example tutorial
pos, dynamics = double_integrator()
reach = Always(10, T, inside(pos, GOAL))
solve!(maximize(robustness(reach), dynamics), Clarabel.Optimizer; silent = true)

recorded = Sampled(0:T, evaluate(pos.values); name = :pos)   # numbers, not variables
reach_avoid = Always(10, T, inside(recorded, GOAL)) ∧ Always(0, T, ¬inside(recorded, OBSTACLE))
round(robustness(reach_avoid); digits = 3)
```

## Summary

- A spec that only *requires* things (`∧`, `Always`, concave predicates) has concave robustness:
  maximising it is a convex problem.
- A spec that *chooses* between things under a requirement, such as avoiding an obstacle at all
  times, is not convex. `normal_form` shows which part decides that, and Convex.jl refuses it.
- `robustness(spec; M)` turns the choices into binaries for an exact mixed-integer solve, and
  `ConvexConcave` makes them locally with a convex solver.
