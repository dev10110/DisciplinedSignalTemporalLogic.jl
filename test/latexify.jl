@test latexify(EXAMPLES[1][1]) == raw"$\Box_{[0,4]}\,\mathrm{above1}(x)$"
@test latexify(EXAMPLES[6][1]) ==
      raw"$\mathrm{nonneg}(x) \,\mathcal{U}_{[1,3]}\, \mathrm{above2}(x)$"
@test latexify(¬(H(above1) ∧ H(nonneg))) ==
      raw"$\neg \left( \mathrm{above1}(x) \wedge \mathrm{nonneg}(x) \right)$"
@test latexify(H(above1) ∧ H(above2) ∧ H(nonneg)) ==
      raw"$\left( \mathrm{above1}(x) \wedge \mathrm{above2}(x) \right) \wedge \mathrm{nonneg}(x)$"
