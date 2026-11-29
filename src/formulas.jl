"""A window from `a` to `b` after now, with `0 ≤ a ≤ b`. The numbers are kept as written."""
struct Between
    a::Real
    b::Real
    function Between(a, b)
        0 <= a <= b || throw(ArgumentError("a window needs 0 ≤ a ≤ b, got [$a, $b]"))
        new(a, b)
    end
end

"""`d + w`: the window `w` shifted later by `d`."""
Base.:+(d::Real, w::Between) = Between(d + w.a, d + w.b)

abstract type Formula end

"""
    μ.(args...)

The formula μ(args...) ≥ 0, for a plain Julia function μ, where each signal among `args` stands
for its value at the time the formula is checked and the other arguments are passed as they are:
`right_of.(pos, 7)` is `right_of(pos(t), 7) ≥ 0`. The dot is Julia's broadcasting, over the times
of the signals. The formula prints with μ's name, so make predicates named functions and pass
their parameters as arguments, rather than capturing them in closures.
"""
struct Holds <: Formula
    μ::Function
    args::Tuple                       # as in μ.(args...): signals and constants
    signals::Vector{AbstractSignal}   # the signals among them
end
Holds(μ::Function, args::Tuple) =
    Holds(μ, args, AbstractSignal[a for a in args if a isa AbstractSignal])

"""μ of the formula's arguments, with each signal `s` among them replaced by `value(s)`."""
apply(h::Holds, value) = h.μ((a isa AbstractSignal ? value(a) : a for a in h.args)...)

# `μ.(args...)` with a signal among the args builds `Holds(μ, args)`, whatever else is there.
struct Predicate <: Broadcast.BroadcastStyle end
Base.broadcastable(s::AbstractSignal) = s
Base.BroadcastStyle(::Type{<:AbstractSignal}) = Predicate()
Base.BroadcastStyle(p::Predicate, ::Broadcast.BroadcastStyle) = p
Base.Broadcast.broadcasted(::Predicate, μ, args...) = Holds(μ, args)

# Without the dot, μ(pos) runs μ on the signal itself, which fails inside μ: say what was meant.
function __init__()
    Base.Experimental.register_error_hint(MethodError) do io, e, argtypes, kwargs
        any(T -> T <: AbstractSignal, argtypes) || return
        print(
            io,
            "\nA signal is not a value: to apply a predicate μ to it, write μ.(signal).",
        )
    end
end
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

"""
    Always(a, b, φ)

φ holds at every time from `a` to `b` after now, with `0 ≤ a ≤ b`: □[a,b] φ.
"""
struct Always <: Formula
    when::Between
    arg::Formula
end
Always(a::Real, b::Real, φ::Formula) = Always(Between(a, b), φ)

"""
    At(t, φ)

φ holds at the time `t` after now: `Always(t, t, φ)`.
"""
At(t::Real, φ::Formula) = Always(t, t, φ)

"""
    Eventually(a, b, φ)

φ holds at some time from `a` to `b` after now, with `0 ≤ a ≤ b`: ◇[a,b] φ.
"""
struct Eventually <: Formula
    when::Between
    arg::Formula
end
Eventually(a::Real, b::Real, φ::Formula) = Eventually(Between(a, b), φ)

"""
    Until(a, b, lhs, rhs)

`rhs` holds at some time s from `a` to `b` after now, and `lhs` at every time from now up to s:
lhs U[a,b] rhs.
"""
struct Until <: Formula
    when::Between
    lhs::Formula
    rhs::Formula
end
Until(a::Real, b::Real, lhs::Formula, rhs::Formula) = Until(Between(a, b), lhs, rhs)

"""
`φ ∧ ψ`, `φ ∨ ψ`, `¬φ`, `φ → ψ`: the logical connectives (typed `\\wedge`, `\\vee`, `\\neg`, `\\to`).
They nest as written: `a ∧ b ∧ c` is `(a ∧ b) ∧ c`, while `∧(a, b, c)` is one conjunction of
three. For a list, use `∧(φs...)`.
"""
∧(φ::Formula, φs::Formula...) = And(Formula[φ, φs...])
∨(φ::Formula, φs::Formula...) = Or(Formula[φ, φs...])
¬(φ::Formula) = Not(φ)
→(φ::Formula, ψ::Formula) = Implies(φ, ψ)

"""
`Negated(μ)` is the predicate −μ. A negation pushed down onto `Holds(μ, args)` becomes
`Holds(Negated(μ), args)`: ¬(μ ≥ 0) is −μ ≥ 0, a predicate like any other. It keeps μ's name.
"""
struct Negated <: Function
    μ::Function
end
Negated(n::Negated) = n.μ   # −(−μ) is μ
(n::Negated)(args...) = -n.μ(args...)
Base.nameof(n::Negated) = nameof(n.μ)
