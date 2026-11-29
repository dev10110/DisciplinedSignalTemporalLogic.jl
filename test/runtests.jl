using Test, Convex, Clarabel, Latexify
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
H(μ, s = x) = Holds(μ, s)

# (spec, normal form, robustness, curvature of the robustness)
examples(s = x) = [
    (Always(Between(0, 4), H(above1, s)), "Atom above1(x) on [0, 4]", -1, CONCAVE),
    (
        Eventually(Between(1, 3), H(above1, s)),
        "SomeTime τ₁ on [1, 3]\n└─ Atom above1(x) at τ₁",
        2,
        CONVEX,
    ),
    (
        Always(Between(0, 2), Always(Between(1, 2), H(above1, s))),
        "Atom above1(x) on [1, 4]",
        -1,
        CONCAVE,
    ),
    (
        Always(Between(0, 2), Eventually(Between(0, 1), H(above1, s))),
        "EveryTime τ₁ on [0, 2]\n└─ SomeTime τ₂ on [τ₁, τ₁ + 1]\n   └─ Atom above1(x) at τ₂",
        0,
        NOTDCP,
    ),
    (
        ¬Always(Between(0, 4), H(above1, s)),
        "SomeTime τ₁ on [0, 4]\n└─ Atom ¬above1(x) at τ₁",
        1,
        CONVEX,
    ),
    (
        Until(Between(1, 3), H(nonneg, s), H(above2, s)),
        "SomeTime τ₁ on [1, 3]\n└─ AllOf\n   ├─ Atom above2(x) at τ₁\n   └─ Atom nonneg(x) on [0, τ₁]",
        0,
        NOTDCP,
    ),
    (
        Always(Between(0, 1), H(above1, s)) ∧ Always(Between(1, 3), H(above1, s)),
        "AllOf\n├─ Atom above1(x) on [0, 1]\n└─ Atom above1(x) on [1, 3]",
        -1,
        CONCAVE,
    ),
    (H(outside, s), "Atom outside(x) at 0", -1, CONVEX),
    (
        Always(Between(0.5, 2.5), H(above1, s)),
        "Atom above1(x) on [0.5, 2.5]",
        -0.5,
        CONCAVE,
    ),
]
const EXAMPLES = examples()
shown(n) = join(DisciplinedSTL.treelines(n), '\n')   # the tree, without curvatures

@testset "DisciplinedSTL" begin
    for f in [
        "time",
        "signals",
        "formulas",
        "normal_form",
        "curvature",
        "robustness",
        "latexify",
        "examples",
    ]
        @testset "$f" include("$f.jl")
    end
end
