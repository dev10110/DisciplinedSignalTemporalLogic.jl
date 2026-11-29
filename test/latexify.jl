@test latexify(EXAMPLES[1][1]) == raw"$\Box_{[0,4]}\,\mathrm{above1}(x)$"
@test latexify(EXAMPLES[6][1]) ==
      raw"$\mathrm{nonneg}(x) \,\mathcal{U}_{[1,3]}\, \mathrm{above2}(x)$"
@test latexify(Not(And([H(above1), H(nonneg)]))) ==
      raw"$\neg \left( \mathrm{above1}(x) \wedge \mathrm{nonneg}(x) \right)$"
