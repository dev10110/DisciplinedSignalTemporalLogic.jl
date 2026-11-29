@testset "example $i" for (i, (spec, _, _, syn, fal)) in enumerate(EXAMPLES)
    @test check(spec, Synthesis()).tag == syn
    @test check(spec, Falsification()).tag == fal
end

r = check(And([H(above1), Eventually(Between(2, 3), H(above2))]), Synthesis())
@test r.offender isa SomeTime && r.path == [2]
@test r.message ==
      "Eventually over [2, 3] needs a discrete choice (MixedInteger) for Synthesis."
@test check(H(outside), Synthesis()).message ==
      "outside(x) has a convex predicate (Nonconvex) for Synthesis."
@test check(Not(H(outside)), Synthesis()).tag == TagConvex
@test check(Always(Between(0, 1), H(outside)), Falsification()).guarantee ==
      DisciplinedSTL.Necessary
@test_throws ArgumentError check(Holds(p -> [p; p], x), Synthesis())
