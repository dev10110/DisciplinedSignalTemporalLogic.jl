@testset "example $i" for (i, (spec, nf)) in enumerate(EXAMPLES)
    @test shown(normal_form(spec)) == nf
end
@test shown(normal_form(above1.(x) → above2.(x))) ==
      "AnyOf\n├─ Atom ¬above1(x) at 0\n└─ Atom above2(x) at 0"
@test shown(normal_form(¬¬above1.(x))) == "Atom above1(x) at 0"
@test shown(normal_form(above1.(x) ∧ above2.(x) ∧ nonneg.(x))) ==
      "AllOf\n├─ AllOf\n│  ├─ Atom above1(x) at 0\n│  └─ Atom above2(x) at 0\n└─ Atom nonneg(x) at 0"   # nests as written
