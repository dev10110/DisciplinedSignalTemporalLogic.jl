@testset "example $i" for (i, (spec, _, _, syn, fal)) in enumerate(EXAMPLES)
    @test check(spec, Synthesis()).tag == syn
    @test check(spec, Falsification()).tag == fal
end

r = check(H(above1) ∧ Eventually(Between(2, 3), H(above2)), Synthesis())
@test r.offender isa SomeTime
@test DisciplinedSTL.message(r) == "Eventually over [2, 3] is MixedInteger for Synthesis."
@test DisciplinedSTL.message(check(H(outside), Synthesis())) ==
      "outside(x) is Nonconvex for Synthesis (its predicate is convex)."
@test check(¬H(outside), Synthesis()).tag == TagConvex
@test_throws ArgumentError check(Holds(p -> [p; p], x), Synthesis())
