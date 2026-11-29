"""A window from `a` to `b` after now, with `0 ≤ a ≤ b`. The numbers are kept as written."""
struct Between
    a::Real
    b::Real
    function Between(a, b)
        0 <= a <= b || throw(ArgumentError("Between needs 0 ≤ a ≤ b, got [$a, $b]"))
        new(a, b)
    end
end

"""`d + w`: the window `w` shifted later by `d`."""
Base.:+(d::Real, w::Between) = Between(d + w.a, d + w.b)

abstract type Formula end

"""`Holds(μ, signals...)`: μ(signals...) ≥ 0, for a plain Julia function μ."""
struct Holds <: Formula
    μ::Function
    signals::Vector{Signal}
end
Holds(μ::Function, signals::Signal...) = Holds(μ, collect(Signal, signals))
struct Not <: Formula
    arg::Formula
end
struct And <: Formula
    args::Vector{Formula}
end
struct Or <: Formula
    args::Vector{Formula}
end
struct Implies <: Formula
    lhs::Formula
    rhs::Formula
end
struct Always <: Formula
    when::Between
    arg::Formula
end
struct Eventually <: Formula
    when::Between
    arg::Formula
end
struct Until <: Formula
    when::Between
    lhs::Formula
    rhs::Formula
end

"""
`φ ∧ ψ`, `φ ∨ ψ`, `¬φ`, `φ → ψ`: the logical connectives (typed `\\wedge`, `\\vee`, `\\neg`, `\\to`).
They nest as written: `a ∧ b ∧ c` is `(a ∧ b) ∧ c`. For a list, use `reduce(∧, φs)`.
"""
∧(φ::Formula, ψ::Formula) = And([φ, ψ])
∨(φ::Formula, ψ::Formula) = Or([φ, ψ])
¬(φ::Formula) = Not(φ)
→(φ::Formula, ψ::Formula) = Implies(φ, ψ)

"""
`Negated(μ)` is the predicate −μ. A negation pushed down onto `Holds(μ, …)` becomes
`Holds(Negated(μ), …)`: ¬(μ ≥ 0) is −μ ≥ 0, a predicate like any other.
"""
struct Negated <: Function
    μ::Function
end
Negated(n::Negated) = n.μ   # −(−μ) is μ
(n::Negated)(states...) = -n.μ(states...)
