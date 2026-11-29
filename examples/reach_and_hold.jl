# Reach a goal region by t = 6 while staying left of x = 9; the design doc's API sketch.
using DisciplinedSTL, Convex, Clarabel, LinearAlgebra

t = 0:0.5:10
P = Variable(2, 21)
U = Variable(2, 20)
pos = Signal(t, P; name = :pos)                       # piecewise linear, t ↦ ℝ²

stay_left(p) = 9 - p[1]
near_goal(p) = 1 - norm(p - [8, 8], Inf)

spec =
    Always(Between(0, 10), Holds(stay_left, pos)) ∧
    Always(Between(6, 6), Holds(near_goal, pos))

ρ = robustness(spec)                                  # concave: maximise it (synthesis)
dynamics = [P[:, k+1] == P[:, k] + 0.5 * U[:, k] for k = 1:20]
problem = maximize(ρ, [dynamics; P[:, 1] == [0, 0]; norm(vec(U), Inf) <= 2])
solve!(problem, Clarabel.Optimizer; silent = true)

value = evaluate(ρ)   # Convex.jl reads the solved robustness; matches the optimum
println("optimum = $(problem.optval), robustness of the solution = $value")
