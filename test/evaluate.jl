@testset "example $i" for (i, (spec, _, ρ)) in enumerate(EXAMPLES)
    @test evaluate(spec) ≈ ρ
end
@test_throws ArgumentError evaluate(Always(Between(0, 5), H(above1)))
