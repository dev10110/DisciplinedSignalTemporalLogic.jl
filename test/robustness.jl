@testset "example $i" for (i, (spec, _, ρ)) in enumerate(EXAMPLES)
    @test robustness(spec) ≈ ρ   # recorded data: a number
    @test evaluate(spec) ≈ ρ
end

# Robustness of solved signals: maximised when concave (synthesis), minimised when convex
# (falsification), with optimum, evaluate and the hand-computed value all agreeing.
X = Variable(1, 5)
xv = Signal(0:4, X; name = :x)
@testset "solve example $i" for i in [1, 2, 3, 5, 7, 8, 9]
    spec, _, ρ, c = examples(xv)[i]
    sense = c == :convex ? minimize : maximize
    problem = sense(robustness(spec), [X == [0 1 3 2 0]])
    solve!(problem, Clarabel.Optimizer; silent = true)
    @test problem.optval ≈ ρ atol = 1e-6
    @test evaluate(spec) ≈ ρ atol = 1e-6
end
@test vexity(robustness(examples(xv)[4][1])) == Convex.NotDcp()   # G F: neither
@test_throws ArgumentError robustness(Always(Between(0, 5), H(above1)))
