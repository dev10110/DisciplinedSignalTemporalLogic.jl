@testset "example $i" for (i, (spec, _, _, c)) in enumerate(EXAMPLES)
    @test curvature(normal_form(spec)) == c
end
@test curvature(normal_form(¬H(outside))) == CONCAVE
@test_throws ArgumentError curvature(normal_form(Holds(x -> [x, x], x)))
@test sprint(show, MIME"text/plain"(), normal_form(EXAMPLES[2][1])) == """
AtSomeTime τ₁ on [1, 3]   Convex
└─ Atom above1(x) at τ₁   Affine"""
