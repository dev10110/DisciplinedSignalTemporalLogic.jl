# Reach a goal region by t = 6 while staying left of x = 9; the design doc's API sketch.
using DisciplinedSTL, Convex, Clarabel, LinearAlgebra

pos = Signal(0:0.5:10; dims = 2, name = :pos)         # piecewise linear, t ↦ ℝ², to design
acc = Sampled(0:0.5:9.5; dims = 2, name = :acc)       # held over each step

stay_left(p) = 9 - p[1]
near_goal(p) = 1 - norm(p - [8, 8], Inf)

stays_left = Always(0, 10, stay_left.(pos))           # μ.(pos): μ of pos, at each time
reaches_goal = At(6, near_goal.(pos))
spec = stays_left ∧ reaches_goal

ρ = robustness(spec)                                  # concave: maximise it (synthesis)
P, U = pos.values, acc.values   # their samples, one per column
dynamics = [P[:, k+1] == P[:, k] + 0.5 * U[:, k] for k = 1:20]
problem = maximize(ρ, [dynamics; pos(0) == [0, 0]; norm(vec(U), Inf) <= 2])
solve!(problem, Clarabel.Optimizer; silent = true)

value = evaluate(ρ)   # Convex.jl reads the solved robustness; matches the optimum
println("optimum = $(problem.optval), robustness of the solution = $value")
