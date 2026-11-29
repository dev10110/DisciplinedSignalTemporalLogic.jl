"""
    Signal(times, values; name = :x)

Piecewise-linear signal t ↦ ℝᵖ. `values` is p × length(times): numbers or a Convex.jl expression.
"""
struct Signal{E}
    name::Symbol
    times::Vector{Float64}
    values::E
end
function Signal(times, values; name::Symbol = :x)
    V = values isa AbstractVector ? permutedims(values) : values
    length(times) >= 2 && issorted(times; lt = <=) ||
        throw(ArgumentError("Signal times must be strictly increasing, length ≥ 2"))
    size(V, 2) == length(times) || throw(
        ArgumentError("Signal $name has $(size(V, 2)) columns for $(length(times)) times"),
    )
    Signal(name, collect(Float64, times), V)
end
dim(s::Signal) = size(s.values, 1)

function (s::Signal)(t::Real)
    first(s.times) <= t <= last(s.times) ||
        throw(ArgumentError("time $t is outside the range of signal $(s.name)"))
    k = min(searchsortedlast(s.times, t), length(s.times) - 1)
    λ = (t - s.times[k]) / (s.times[k+1] - s.times[k])
    λ == 0 ? s.values[:, k] :
    λ == 1 ? s.values[:, k+1] : (1 - λ) * s.values[:, k] + λ * s.values[:, k+1]
end

"""The signal with its values read out as numbers (after a solve, for Convex.jl values)."""
numeric(s::Signal{<:AbstractMatrix{<:Real}}) = s
numeric(s::Signal) =
    Signal(s.name, s.times, reshape(Convex.evaluate(s.values), size(s.values)))
