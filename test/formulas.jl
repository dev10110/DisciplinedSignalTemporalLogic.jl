a, b, c = above1.(x), above2.(x), nonneg.(x)   # μ.(signal): μ holds of the signal's value
@test (a∧b∧c).args[1].args == [a, b]   # nests as written: (a ∧ b) ∧ c
@test (a∨b∧c).args[2].args == [b, c]   # ∧ binds tighter than ∨
@test (¬a).arg === a
@test_throws ArgumentError Always(2, 1, a)   # windows need 0 ≤ a ≤ b
@test_throws ArgumentError Eventually(-1, 1, a)
@test At(2, a).when == Always(2, 2, a).when

# Other arguments are passed as they are, and printed with the predicate's name.
near(v, c, r) = r - abs(v - c)
@test string(near.(x, 3, 1)) == "near(x, 3, 1)"
@test robustness(near.(x, 3, 1); at = 2) == 1   # x(2) = 3
hint = try
    above1(x)   # without the dot: the predicate runs on the signal itself
catch e
    sprint(showerror, e)
end
@test occursin("μ.(signal)", hint)
