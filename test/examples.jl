module ReachAndHold
include(joinpath(@__DIR__, "..", "examples", "reach_and_hold.jl"))
end
@test ReachAndHold.ρ_value > 0
@test ReachAndHold.robustness ≈ ReachAndHold.ρ_value atol = 1e-6
