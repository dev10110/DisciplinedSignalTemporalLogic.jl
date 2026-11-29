@testset "example $i" for (i, (spec, nf)) in enumerate(EXAMPLES)
    @test shown(normal_form(spec, Synthesis())) == nf
end
@test shown(normal_form(H(above1) → H(above2), Synthesis())) ==
      "AnyOf\n├─ Atom ¬above1(x) at 0\n└─ Atom above2(x) at 0"
@test shown(normal_form(¬¬H(above1), Synthesis())) == "Atom above1(x) at 0"
@test shown(normal_form(H(above1) ∧ H(above2) ∧ H(nonneg), Synthesis())) ==
      "AllOf\n├─ Atom above1(x) at 0\n├─ Atom above2(x) at 0\n└─ Atom nonneg(x) at 0"   # flattened
