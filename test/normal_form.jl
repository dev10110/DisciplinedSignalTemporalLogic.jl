@testset "example $i" for (i, (spec, nf)) in enumerate(EXAMPLES)
    @test shown(normal_form(spec)) == nf
end
@test shown(normal_form(H(above1) → H(above2))) ==
      "AnyOf\n├─ Atom ¬above1(x) at 0\n└─ Atom above2(x) at 0"
@test shown(normal_form(¬¬H(above1))) == "Atom above1(x) at 0"
@test shown(normal_form(H(above1) ∧ H(above2) ∧ H(nonneg))) ==
      "AllOf\n├─ AllOf\n│  ├─ Atom above1(x) at 0\n│  └─ Atom above2(x) at 0\n└─ Atom nonneg(x) at 0"   # nests as written
