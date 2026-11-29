@testset "example $i" for (i, (spec, nf)) in enumerate(EXAMPLES)
    @test shown(normal_form(spec)) == nf
end
@test shown(normal_form(Implies(H(above1), H(above2)))) ==
      "AnyOf\n├─ Atom ¬above1(x) at 0\n└─ Atom above2(x) at 0"
@test shown(normal_form(Holds(p -> p[1], x))) == "Atom μ₁(x) at 0"
@test shown(
    normal_form(
        ¬Eventually(Between(0, 1), H(above1)) ∧ ¬Eventually(Between(1, 2), H(above1)),
    ),
) == "Atom ¬above1(x) on [0, 2]"   # negated predicates still merge
@test shown(normal_form(¬¬H(above1))) == "Atom above1(x) at 0"
