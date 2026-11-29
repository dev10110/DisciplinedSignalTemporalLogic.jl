@testset "example $i" for (i, (spec, _, _, syn, fal)) in enumerate(EXAMPLES)
    @test tag(spec, Synthesis()) == syn
    @test tag(spec, Falsification()) == fal
end
@test tag(¬H(outside), Synthesis()) == TagConvex
@test_throws ArgumentError tag(Holds(p -> [p; p], x), Synthesis())
@test DisciplinedSTL.offender(normal_form(EXAMPLES[4][1], Synthesis())) isa EveryTime   # min over a choice
@test sprint(show, MIME"text/plain"(), normal_form(EXAMPLES[2][1], Synthesis())) == """
SomeTime τ₁ on [1, 3]     Decomposable
└─ Atom above1(x) at τ₁   Convex"""
