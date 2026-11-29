"""
    Signal(times, values; name = :x)

Piecewise-linear signal through `values` at `times`, numbers or a Convex.jl expression. A scalar
signal t ↦ ℝ has a vector of `length(times)` values (e.g. `Variable(K)`); a vector signal t ↦ ℝᵖ
has a p × `length(times)` matrix of them (e.g. `Variable(p, K)`), one column per time.
"""
struct Signal{E}
    name::Symbol
    times::Vector{Float64}
    values::E
end
function Signal(times, values; name::Symbol = :x)
    length(times) >= 2 && issorted(times; lt = <=) ||
        throw(ArgumentError("Signal times must be strictly increasing, length ≥ 2"))
    count = size(values, 2) == 1 ? length(values) : size(values, 2)   # scalar or vector signal
    count == length(times) ||
        throw(ArgumentError("Signal $name has $count values for $(length(times)) times"))
    Signal(name, collect(Float64, times), values)
end

"""The value at the k-th breakpoint: an entry of a scalar signal, a column of a vector signal."""
breakpoint(s::Signal, k) = size(s.values, 2) == 1 ? s.values[k] : s.values[:, k]

function (s::Signal)(t::Real)
    first(s.times) <= t <= last(s.times) ||
        throw(ArgumentError("time $t is outside the range of signal $(s.name)"))
    k = min(searchsortedlast(s.times, t), length(s.times) - 1)
    λ = (t - s.times[k]) / (s.times[k+1] - s.times[k])
    λ == 0 && return breakpoint(s, k)   # at a breakpoint, no interpolation
    λ == 1 && return breakpoint(s, k + 1)
    (1 - λ) * breakpoint(s, k) + λ * breakpoint(s, k + 1)
end
