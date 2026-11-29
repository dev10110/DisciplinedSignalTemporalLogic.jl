using Test, Convex, Clarabel, HiGHS, Latexify
using DisciplinedSTL
using DisciplinedSTL: curvature
const CONCAVE, CONVEX, NOTDCP =
    Convex.ConcaveVexity(), Convex.ConvexVexity(), Convex.NotDcp()

# The design doc's worked examples: one scalar signal, hand-checkable values.
x = Signal(0:4, [0, 1, 3, 2, 0]; name = :x)   # a scalar signal: x(0..4) = 0, 1, 3, 2, 0
above1(x) = x - 1
above2(x) = x - 2
nonneg(x) = x
outside(x) = abs(x) - 1                         # convex, not concave

# (spec, normal form, robustness, curvature of the robustness)
examples(s = x) = [
    (Always(0, 4, above1.(s)), "Atom above1(x) on [0, 4]", -1, CONCAVE),
    (
        Eventually(1, 3, above1.(s)),
        "AtSomeTime τ₁ on [1, 3]\n└─ Atom above1(x) at τ₁",
        2,
        CONVEX,
    ),
    (Always(0, 2, Always(1, 2, above1.(s))), "Atom above1(x) on [1, 4]", -1, CONCAVE),
    (
        Always(0, 2, Eventually(0, 1, above1.(s))),
        "AtAllTimes τ₁ on [0, 2]\n└─ AtSomeTime τ₂ on [τ₁, τ₁ + 1]\n   └─ Atom above1(x) at τ₂",
        0,
        NOTDCP,
    ),
    (
        ¬Always(0, 4, above1.(s)),
        "AtSomeTime τ₁ on [0, 4]\n└─ Atom ¬above1(x) at τ₁",
        1,
        CONVEX,
    ),
    (
        Until(1, 3, nonneg.(s), above2.(s)),
        "AllOf\n├─ Atom nonneg(x) on [0, 1]\n└─ UntilNode τ₁ on [1, 3], τ₂ on [1, τ₁]\n   ├─ Atom nonneg(x) at τ₂\n   └─ Atom above2(x) at τ₁",
        0,
        NOTDCP,
    ),
    (
        Always(0, 1, above1.(s)) ∧ Always(1, 3, above1.(s)),
        "AllOf\n├─ Atom above1(x) on [0, 1]\n└─ Atom above1(x) on [1, 3]",
        -1,
        CONCAVE,
    ),
    (outside.(s), "Atom outside(x) at 0", -1, CONVEX),
    (Always(0.5, 2.5, above1.(s)), "Atom above1(x) on [0.5, 2.5]", -0.5, CONCAVE),
]
const EXAMPLES = examples()
shown(n) = join(DisciplinedSTL.treelines(n), '\n')   # the tree, without curvatures

@testset "DisciplinedSTL" begin
    for f in [
        "signals",
        "formulas",
        "normal_form",
        "curvature",
        "robustness",
        "choices",
        "latexify",
        "examples",
    ]
        @testset "$f" include("$f.jl")
    end
end
