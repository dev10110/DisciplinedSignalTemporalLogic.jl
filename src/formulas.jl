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
∧(φ::Formula, ψ::Formula) = And([parts(And, φ); parts(And, ψ)])
∨(φ::Formula, ψ::Formula) = Or([parts(Or, φ); parts(Or, ψ)])
¬(φ::Formula) = Not(φ)
→(φ::Formula, ψ::Formula) = Implies(φ, ψ)
parts(T, φ) = φ isa T ? φ.args : [φ]

"""
`Negated(μ)` is the predicate −μ. A negation pushed down onto `Holds(μ, …)` becomes
`Holds(Negated(μ), …)`: ¬(μ ≥ 0) is −μ ≥ 0, a predicate like any other.
"""
struct Negated <: Function
    μ::Function
end
(n::Negated)(states...) = -n.μ(states...)
negation(μ::Function) = Negated(μ)
negation(n::Negated) = n.μ

"""Predicate name: `nameof(μ)`, or `μ` for anonymous functions."""
pname(μ) = startswith(string(nameof(μ)), '#') ? "μ" : string(nameof(μ))
pname(n::Negated) = "¬" * pname(n.μ)
subscript(k) = join(Char(0x2080 + d) for d in reverse(digits(k)))
label(h::Holds) = pname(h.μ) * "(" * join((s.name for s in h.signals), ", ") * ")"
