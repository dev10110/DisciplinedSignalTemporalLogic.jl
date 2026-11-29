@testset "example $i" for (i, (spec, _, _, c)) in enumerate(EXAMPLES)
    @test curvature(normal_form(spec)) == c
end
@test curvature(normal_form(¬H(outside))) == :concave
@test_throws ArgumentError curvature(normal_form(Holds(p -> [p; p], x)))
@test sprint(show, MIME"text/plain"(), normal_form(EXAMPLES[2][1])) == """
SomeTime τ₁ on [1, 3]     convex
└─ Atom above1(x) at τ₁   affine"""
