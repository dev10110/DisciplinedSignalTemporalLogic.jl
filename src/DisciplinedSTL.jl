"""
Signal Temporal Logic specs as plain Julia values, whose robustness is a Convex.jl expression:
maximise it for synthesis, minimise it for falsification, with Convex.jl's DCP rules deciding
whether the problem is convex.
"""
module DisciplinedSTL

import AbstractTrees, Convex
import AbstractTrees: children
using AbstractTrees: PreOrderDFS, print_tree

export AbstractSignal, Signal, Sampled, Always, At, Eventually, Until, ∧, ∨, ¬, →
export normal_form, robustness, ConvexConcave

include("signals.jl")
include("formulas.jl")
include("normal_form.jl")
include("curvature.jl")
include("choice.jl")
include("robustness.jl")
include("convex_concave.jl")
include("show.jl")

end
