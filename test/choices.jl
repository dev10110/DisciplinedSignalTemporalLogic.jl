# With a big-M constant, robustness that is neither concave nor convex makes its choices with
# binaries, and a mixed-integer solver maximises it.
X = Variable(5)
xv = Signal(0:4, X; name = :x)
@testset "choices agree with example $i" for i in [1, 2, 3, 4, 5, 6, 7, 9]
    spec, _, ρ = examples(xv)[i]
    problem = maximize(robustness(spec; M = 1000), [X == [0, 1, 3, 2, 0]])
    solve!(problem, HiGHS.Optimizer; silent = true)
    @test problem.optval ≈ ρ atol = 1e-6
end
until = Until(1, 3, nonneg.(xv), above2.(xv))   # Until and Release with choices
@testset "choices: $(name)" for (name, spec, ρ) in
                                [("until", until, 1), ("release", ¬until, -1)]
    problem = maximize(robustness(spec; at = 1, M = 1000), [X == [0, 1, 3, 2, 0]])
    solve!(problem, HiGHS.Optimizer; silent = true)
    @test problem.optval ≈ ρ atol = 1e-6
end

# Keep |x| ≥ 1 after the start, in steps of at most 2 from x = 0: x(1) = ±2 is the worst.
below_minus1(x) = -x - 1
spec = Always(1, 4, above1.(xv) ∨ below_minus1.(xv))   # |x| ≥ 1, as a choice
steps = [X[1] == 0, abs(X[2:5] - X[1:4]) <= 2, abs(X) <= 3]
ρ = robustness(spec; M = 1000)
problem = maximize(ρ, steps)
solve!(problem, HiGHS.Optimizer; silent = true)
@test problem.optval ≈ 1 atol = 1e-6
@test evaluate(ρ) ≈ 1 atol = 1e-6   # evaluate gives the true max
# Choices only maximise: minimising (to falsify) is refused; maximise the robustness of ¬spec
@test_throws Convex.DCPViolationError solve!(minimize(ρ, steps), HiGHS.Optimizer)
# ConvexConcave is local: from the relaxation it can settle below the best, robustness 1.
solve!(problem, ConvexConcave(Clarabel.Optimizer); silent = true)
@test -1e-6 <= problem.optval <= 1 + 1e-6
@test evaluate(ρ) >= problem.optval - 1e-6   # its choices bound the robustness from below
solve!(problem, HiGHS.Optimizer; silent = true)   # and the choices are binary again afterwards
@test problem.optval ≈ 1 atol = 1e-6
