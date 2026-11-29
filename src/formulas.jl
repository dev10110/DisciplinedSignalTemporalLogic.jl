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
Chains like `a ∧ b ∧ c` build one flat conjunction; for a list, use `reduce(∧, φs)`.
"""
∧(φ::Formula, ψ::Formula) = And([φ, ψ])
∨(φ::Formula, ψ::Formula) = Or([φ, ψ])
∧(φ::And, ψ::Formula) = And([φ.args; ψ])   # ∧ is left-associative: a ∧ b ∧ c is (a ∧ b) ∧ c
∨(φ::Or, ψ::Formula) = Or([φ.args; ψ])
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

Base.nameof(n::Negated) = Symbol("¬", nameof(n.μ))
label(h::Holds) = "$(nameof(h.μ))(" * join((s.name for s in h.signals), ", ") * ")"
