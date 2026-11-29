a, b, c = H(above1), H(above2), H(nonneg)
@test (a ∧ b ∧ c).args == [a, b, c] && (a ∨ b ∨ c).args == [a, b, c]
@test (a∨b∧c).args[2].args == [b, c]   # ∧ binds tighter than ∨
@test (¬a).arg === a
