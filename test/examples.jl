module ReachAndHold
include(joinpath(@__DIR__, "..", "examples", "reach_and_hold.jl"))
end
@test ReachAndHold.problem.optval > 0
@test ReachAndHold.value ≈ ReachAndHold.problem.optval atol = 1e-6

module Stlpy
include(joinpath(@__DIR__, "..", "examples", "stlpy.jl"))
end
@testset "stlpy: $benchmark" for (benchmark, T) in
                                 [(Stlpy.reach_avoid, 10), (Stlpy.door_puzzle, 20)]
    pos, dynamics = Stlpy.double_integrator(T)
    problem = maximize(robustness(benchmark(pos, T); M = 1000), dynamics)
    solve!(problem, HiGHS.Optimizer; silent = true)
    @test problem.optval ≈ 0.5 atol = 1e-6   # half the goal's width: the best possible
    recorded = Sampled(0:T, evaluate(pos.values); name = :pos)   # the solution, as data
    @test robustness(benchmark(recorded, T)) ≈ 0.5 atol = 1e-6
end
