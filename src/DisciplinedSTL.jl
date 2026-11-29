"""
Signal Temporal Logic specs as plain Julia values, checked for discipline (convexity of robustness)
for synthesis or falsification, and compiled to Convex.jl when disciplined.
"""
module DisciplinedSTL

import AbstractTrees, Convex
using AbstractTrees: PreOrderDFS, print_tree
using Convex: evaluate

export Between, Signal, Holds, Not, And, Or, Implies, Always, Eventually, Until, ∧, ∨, ¬
export Synthesis, Falsification, normal_form, check, compile, evaluate

include("time.jl")
include("signals.jl")
include("formulas.jl")
include("normal_form.jl")
include("check.jl")
include("show.jl")
include("compile.jl")
include("evaluate.jl")

end
