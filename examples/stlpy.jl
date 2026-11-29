# Benchmarks in the style of stlpy's: a double integrator in the plane must reach goals and avoid
# rectangular obstacles. Choices under requirements make these neither concave nor convex, so
# their robustness makes its choices with a big-M constant and a mixed-integer solver maximises it.
using DisciplinedSTL, Convex, HiGHS, LinearAlgebra

# The faces of a rectangle, as predicates of a position p: on the far side of x, or of y.
right_of(p, x) = p[1] - x
left_of(p, x) = x - p[1]
above(p, y) = p[2] - y
below(p, y) = y - p[2]

"""Inside the rectangle `(x0, x1, y0, y1)`: on the inner side of each of its four faces."""
inside(pos::AbstractSignal, (x0, x1, y0, y1)) =
    ∧(right_of.(pos, x0), left_of.(pos, x1), above.(pos, y0), below.(pos, y1))

const GOAL, OBSTACLE = (7, 8, 8, 9), (3, 5, 4, 6)

reach_avoid(pos, T) =
    Eventually(0, T, inside(pos, GOAL)) ∧ Always(0, T, ¬inside(pos, OBSTACLE))

function either_or(pos, T; dwell = 3)
    visit(target) = Eventually(0, T - dwell, Always(0, dwell, inside(pos, target)))
    ∧(
        Always(0, T, ¬inside(pos, OBSTACLE)),
        visit((1, 2, 6, 7)) ∨ visit((7, 8, 4.5, 5.5)),
        Eventually(0, T, inside(pos, GOAL)),
    )
end

function narrow_passage(pos, T)
    obstacles = [(2, 5, 4, 6), (5.5, 9, 3.8, 5.7), (4.6, 8, 0.5, 3.5), (2.2, 4.4, 6.4, 11)]
    avoid = ∧((¬inside(pos, obstacle) for obstacle in obstacles)...)
    goals = inside(pos, GOAL) ∨ inside(pos, (9.5, 10.5, 1.5, 2.5))
    Always(0, T, avoid) ∧ Eventually(0, T, goals)
end

# Visit at least one target of each group, while avoiding the obstacle.
function multi_target(pos, T)
    groups = [[(1, 2, 6, 7), (8, 9, 1, 2)], [(7, 8, 8, 9), (6, 7, 2, 3)]]
    visit(targets) = Eventually(0, T, ∨((inside(pos, target) for target in targets)...))
    ∧(Always(0, T, ¬inside(pos, OBSTACLE)), (visit(group) for group in groups)...)
end

# Keep out of the door until the key is reached, then go through it to the goal.
function door_puzzle(pos, T)
    walls = ¬inside(pos, (5, 6, 0, 4)) ∧ ¬inside(pos, (5, 6, 6, 10))
    door, key, goal = (5, 6, 4, 6), (1, 2, 7, 8), (8, 9, 1, 2)
    ∧(
        Always(0, T, walls),
        Until(0, T, ¬inside(pos, door), inside(pos, key)),
        Eventually(0, T, inside(pos, goal)),
    )
end

"""
A double integrator from rest at `start`, with accelerations bounded by 1, as Convex.jl
constraints, and its position as a discrete-time signal.
"""
function double_integrator(T; start = [2, 2])
    pos, vel = Sampled(0:T; dims = 2, name = :pos), Sampled(0:T; dims = 2, name = :vel)
    acc = Sampled(0:(T-1); dims = 2, name = :acc)   # held from each step to the next
    P, V, U = pos.values, vel.values, acc.values
    dynamics = [
        [P[:, k+1] == P[:, k] + V[:, k] for k = 1:T]
        [V[:, k+1] == V[:, k] + U[:, k] for k = 1:T]
        pos(0) == start
        vel(0) == [0, 0]
        norm(vec(U), Inf) <= 1
    ]
    pos, dynamics
end

if abspath(PROGRAM_FILE) == @__FILE__
    for (benchmark, T) in [
        (reach_avoid, 10),
        (either_or, 14),
        (narrow_passage, 15),
        (multi_target, 15),
        (door_puzzle, 20),
    ]
        pos, dynamics = double_integrator(T)
        spec = benchmark(pos, T)
        problem = maximize(robustness(spec; M = 1000), dynamics)
        time = @elapsed solve!(problem, HiGHS.Optimizer; silent = true)
        ρ, seconds = round(problem.optval; digits = 3), round(time; digits = 1)
        println(rpad(benchmark, 16), "robustness $ρ in $seconds s")
    end
end
