@test_throws ArgumentError Between(2, 1)
@test_throws ArgumentError Between(-1, 1)
a, b, c = H(above1), H(above2), H(nonneg)
@test (a∧b∧c).args[1].args == [a, b]   # nests as written: (a ∧ b) ∧ c
@test (a∨b∧c).args[2].args == [b, c]   # ∧ binds tighter than ∨
@test (¬a).arg === a
