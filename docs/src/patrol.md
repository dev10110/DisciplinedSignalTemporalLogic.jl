# Example: a two-robot patrol

Two robots share a job. From time 6 on, at least one of them must be at a lookout post at every
step; each must also, at some point, visit its own task area; and they must never collide. Neither
robot can do its task while the other is away, so they have to take turns: one keeps watch while
the other leaves, then they swap.

As an optimal control problem this is awkward to write by hand: it needs an assignment of who
watches at each time, a choice of when each robot visits its task, and a choice of how the two
keep apart, and the dynamics decide which combinations are feasible. In STL it is four lines, and
the solver finds the schedule. The setup follows the [Tutorial](tutorial.md): double integrators,
predicates as plain functions, and boxes as the `∧` of their faces. Each robot also stays in the
10 × 10 workspace and reports its control effort, for the objective below.

```@example patrol
using DisciplinedSTL, Convex, HiGHS, LinearAlgebra

T = 20
function robot(name, start)
    pos = Sampled(0:T; dims = 2, name)
    vel = Sampled(0:T; dims = 2)
    acc = Sampled(0:T-1; dims = 2)
    P, V, U = pos.values, vel.values, acc.values
    dynamics = [
        [P[:, k+1] == P[:, k] + V[:, k] for k = 1:T]
        [V[:, k+1] == V[:, k] + U[:, k] for k = 1:T]
        pos(0) == start
        vel(0) == [0, 0]
        norm(vec(U), Inf) <= 1
        0 <= P
        P <= 10
    ]
    effort = sum(abs(U))
    pos, dynamics, effort
end
a, dynamics_a, effort_a = robot(:a, [1, 1])
b, dynamics_b, effort_b = robot(:b, [2, 1])

right_of(p, x) = p[1] - x
left_of(p, x) = x - p[1]
above(p, y) = p[2] - y
below(p, y) = y - p[2]
inside(pos, (x0, x1, y0, y1)) =
    ∧(right_of.(pos, x0), left_of.(pos, x1), above.(pos, y0), below.(pos, y1))

POST, TASK_A, TASK_B = (4, 6, 4, 6), (0, 2, 8, 10), (8, 10, 0, 2)
nothing # hide
```

Keeping two robots apart is a predicate of *both* their positions. In the max-norm, robot `p` is
at least `d` from robot `q` when it is at least `d` east, west, north or south of it, so
separation is the `∨` of four half-planes in the difference of positions:

```@example patrol
east_of(p, q, d) = p[1] - q[1] - d
north_of(p, q, d) = p[2] - q[2] - d
apart(p, q, d) = ∨(east_of.(p, q, d), east_of.(q, p, d), north_of.(p, q, d), north_of.(q, p, d))
nothing # hide
```

## The specification

```@example patrol
someone_watches = Always(6, T, inside(a, POST) ∨ inside(b, POST))
tasks_done = Eventually(0, T, inside(a, TASK_A)) ∧ Eventually(0, T, inside(b, TASK_B))
no_collision = Always(0, T, apart(a, b, 0.5))
patrol = someone_watches ∧ tasks_done ∧ no_collision
nothing # hide
```

Each `∨` and `Eventually` is a choice: who watches at each time, when each task is visited, and
which side each robot keeps to. Under the `Always`s these choices make the robustness neither
concave nor convex; the normal form shows where:

```@example patrol
normal_form(patrol)
```

## Solving

With a big-M constant, the choices become binary variables, and HiGHS searches over them exactly.
Robustness is an ordinary Convex.jl expression, so it combines with other terms; a small effort
penalty picks, among the most robust trajectories, ones without needless manoeuvres:

```@example patrol
ρ = robustness(patrol; M = 100)
problem = maximize(ρ - 0.01 * (effort_a + effort_b), [dynamics_a; dynamics_b])
solve!(problem, HiGHS.Optimizer; silent = true)
round(evaluate(ρ); digits = 3)
```

A positive robustness means the whole patrol is met with that margin: someone is always at least
0.5 inside the post, both tasks are reached 0.5 inside their areas, and the robots never come
within 0.5 + 0.5 of each other.

The animation shows one frame per time step; the post darkens once someone must be on watch:

```@example patrol
using Plots
box((x0, x1, y0, y1)) = Shape([x0, x1, x1, x0], [y0, y0, y1, y1])
robots = [(evaluate(a.values), "a", :royalblue), (evaluate(b.values), "b", :darkorange)]
animation = @animate for k in [0:T; fill(T, 6)]   # hold the last frame before looping
    plot(box(POST); color = :gray, alpha = k >= 6 ? 0.6 : 0.2, label = "post")
    plot!(box(TASK_A); color = :royalblue, alpha = 0.2, label = "task a")
    plot!(box(TASK_B); color = :darkorange, alpha = 0.2, label = "task b")
    for (P, name, color) in robots
        plot!(P[1, 1:k+1], P[2, 1:k+1]; color, alpha = 0.5, label = "")
        scatter!(P[1, k+1:k+1], P[2, k+1:k+1]; color, markersize = 7, label = "robot $name")
    end
    plot!(; title = "t = $k", aspect_ratio = :equal, xlims = (0, 10), ylims = (0, 10))
end
gif(animation, "patrol.gif"; fps = 4, show_msg = false)
nothing # hide
```

![](patrol.gif)

## The handoff

Who watches when is easiest to see over time. On the recorded trajectories, the robustness of
`inside(robot, POST)` at each time is how far inside the post that robot is, positive exactly when
it is there:

```@example patrol
recorded(robot) = Sampled(0:T, evaluate(robot.values); name = robot.name)
depth(robot, t) = robustness(At(t, inside(recorded(robot), POST)))

plt = plot(; xlabel = "time", ylabel = "depth inside the post", legend = :outerbottom, legend_column = 3)
vspan!(plt, [6, T]; color = :gray, alpha = 0.15, label = "someone must watch")
hline!(plt, [0]; color = :black, label = "")
for (robot, color) in [(a, :royalblue), (b, :darkorange)]
    plot!(plt, 0:T, [depth(robot, t) for t = 0:T]; color, marker = :circle, label = "robot $(robot.name)")
end
savefig("handoff.svg"); nothing # hide
```

![](handoff.svg)

In the shaded window at least one curve is always at or above 0.5: robot `b` keeps watch while `a`
visits its task, and `a` takes over when it returns, freeing `b` to reach its own task by the end.
Neither the order of the trips nor the time of the handoff was written anywhere: they are the
solver's choices, made to satisfy every part of the specification with the largest margin.
