module ReachAndHold
include(joinpath(@__DIR__, "..", "examples", "reach_and_hold.jl"))
end
@test ReachAndHold.problem.optval > 0
@test ReachAndHold.value ≈ ReachAndHold.problem.optval atol = 1e-6
