"""
Signal Temporal Logic specs as plain Julia values, whose robustness is a Convex.jl expression:
maximise it for synthesis, minimise it for falsification, with Convex.jl's DCP rules deciding
whether the problem is convex.
"""
module DisciplinedSTL

import AbstractTrees, Convex
using AbstractTrees: PreOrderDFS, print_tree

export Between, Signal, Sampled, Holds, Always, Eventually, Until, ∧, ∨, ¬, →
export normal_form, robustness

include("signals.jl")
include("formulas.jl")
include("normal_form.jl")
include("curvature.jl")
include("robustness.jl")
include("show.jl")

end
