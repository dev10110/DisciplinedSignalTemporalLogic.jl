using Test, Convex, Clarabel, Latexify
using DisciplinedSTL
using DisciplinedSTL:
    NotDisciplinedError,
    EveryTime,
    TagConvex,
    TagDecomposable,
    TagMixedInteger,
    TagNonconvex

# The design doc's worked examples: one scalar signal, hand-checkable values.
x = Signal(0:4, [0 1 3 2 0]; name = :x)   # x(0..4) = 0, 1, 3, 2, 0
above1(p) = p[1] - 1
above2(p) = p[1] - 2
nonneg(p) = p[1]
outside(p) = abs(p[1]) - 1                 # convex, not concave
H(μ, s = x) = Holds(μ, s)

const C, D, M, N = TagConvex, TagDecomposable, TagMixedInteger, TagNonconvex
# (spec, normal form, evaluate, synthesis tag, falsification tag)
examples(s = x) = [
    (Always(Between(0, 4), H(above1, s)), "Atom above1(x) on [0, 4]", -1, C, D),
    (
        Eventually(Between(1, 3), H(above1, s)),
        "SomeTime τ₁ on [1, 3]\n└─ Atom above1(x) at τ₁",
        2,
        D,
        C,
    ),
    (
        Always(Between(0, 2), Always(Between(1, 2), H(above1, s))),
        "Atom above1(x) on [1, 4]",
        -1,
        C,
        D,
    ),
    (
        Always(Between(0, 2), Eventually(Between(0, 1), H(above1, s))),
        "EveryTime τ₁ on [0, 2]\n└─ SomeTime τ₂ on [τ₁, τ₁ + 1]\n   └─ Atom above1(x) at τ₂",
        0,
        M,
        D,
    ),
    (
        ¬Always(Between(0, 4), H(above1, s)),
        "SomeTime τ₁ on [0, 4]\n└─ Atom ¬above1(x) at τ₁",
        1,
        D,
        C,
    ),
    (
        Until(Between(1, 3), H(nonneg, s), H(above2, s)),
        "SomeTime τ₁ on [1, 3]\n└─ AllOf\n   ├─ Atom above2(x) at τ₁\n   └─ Atom nonneg(x) on [0, τ₁]",
        0,
        D,
        M,
    ),
    (
        Always(Between(0, 1), H(above1, s)) ∧ Always(Between(1, 3), H(above1, s)),
        "AllOf\n├─ Atom above1(x) on [0, 1]\n└─ Atom above1(x) on [1, 3]",
        -1,
        C,
        D,
    ),
    (H(outside, s), "Atom outside(x) at 0", -1, N, C),
    (Always(Between(0.5, 2.5), H(above1, s)), "Atom above1(x) on [0.5, 2.5]", -0.5, C, D),
]
const EXAMPLES = examples()
shown(n) = join(DisciplinedSTL.treelines(n), '\n')   # the tree, without tags
tag = DisciplinedSTL.tag
compile_error(spec) =
    try
        compile(spec, Synthesis())
    catch e
        e
    end

@testset "DisciplinedSTL" begin
    for f in [
        "time",
        "signals",
        "formulas",
        "normal_form",
        "tags",
        "compile",
        "evaluate",
        "latexify",
        "examples",
    ]
        @testset "$f" include("$f.jl")
    end
end
