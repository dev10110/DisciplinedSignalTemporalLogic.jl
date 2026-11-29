@test latexify(EXAMPLES[1][1]) == raw"$\Box_{[0,4]}\,\mathrm{above1}(x)$"
@test latexify(EXAMPLES[6][1]) ==
      raw"$\mathrm{nonneg}(x) \,\mathcal{U}_{[1,3]}\, \mathrm{above2}(x)$"
@test latexify(¬(above1.(x) ∧ nonneg.(x))) ==
      raw"$\neg \left( \mathrm{above1}(x) \wedge \mathrm{nonneg}(x) \right)$"
@test latexify(above1.(x) ∧ above2.(x) ∧ nonneg.(x)) ==
      raw"$\left( \mathrm{above1}(x) \wedge \mathrm{above2}(x) \right) \wedge \mathrm{nonneg}(x)$"
