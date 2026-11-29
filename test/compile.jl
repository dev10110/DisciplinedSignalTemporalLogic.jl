X = Variable(1, 5)
xv = Signal(0:4, X; name = :x)
@testset "agrees with evaluate: example $i" for i in [1, 3, 7, 9]
    spec = examples(xv)[i][1]
    ρ, cons = compile(spec, Synthesis())
    solve!(maximize(ρ, [cons; X == [0 1 3 2 0]]), Clarabel.Optimizer; silent = true)
    @test evaluate(spec) ≈ evaluate(ρ) atol = 1e-6
    @test evaluate(spec) ≈ EXAMPLES[i][3] atol = 1e-6
end

e = try
    compile(EXAMPLES[2][1], Synthesis())
catch e
    e
end
@test e isa NotDisciplinedError && e.report.offender.source === EXAMPLES[2][1]
@test_throws ArgumentError compile(Always(Between(0, 5), H(above1)), Synthesis())
@test_throws ErrorException compile(H(above1), Falsification())
