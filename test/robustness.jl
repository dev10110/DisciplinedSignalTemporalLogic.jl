@testset "example $i" for (i, (spec, _, ρ)) in enumerate(EXAMPLES)
    @test robustness(spec) ≈ ρ   # recorded data: a number
end

# Robustness of solved signals: maximised when concave (synthesis), minimised when convex
# (falsification), with the optimum and the evaluated expression matching the hand-computed value.
X = Variable(5)
xv = Signal(0:4, X; name = :x)
@testset "solve example $i" for i in [1, 2, 3, 5, 7, 8, 9]
    spec, _, ρ, c = examples(xv)[i]
    sense = c == CONVEX ? minimize : maximize
    ρ_expr = robustness(spec)
    problem = sense(ρ_expr, [X == [0, 1, 3, 2, 0]])
    solve!(problem, Clarabel.Optimizer; silent = true)
    @test problem.optval ≈ ρ atol = 1e-6
    @test evaluate(ρ_expr) ≈ ρ atol = 1e-6   # Convex.jl reads the solved robustness back
end
@test vexity(robustness(examples(xv)[4][1])) == Convex.NotDcp()   # G F: neither
@test_throws ArgumentError robustness(Always(Between(0, 5), H(above1)))
@test robustness(Eventually(Between(0, 1), H(above1)); at = 1) == 2   # x on [1, 2] reaches 3
until = Until(Between(1, 3), H(nonneg), H(above2))   # from t = 1: best switch 2, where x = 3
@test robustness(until; at = 1) == 1 && robustness(¬until; at = 1) == -1   # Until and Release
