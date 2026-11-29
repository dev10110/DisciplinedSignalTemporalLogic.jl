"""
A signal: values over time, as numbers or a Convex.jl expression. A representation implements

- `s(t)`: the value at time `t`;
- `times(s, lo, hi)`: the times in `[lo, hi]` that decide a predicate of `s` over that window.

A scalar signal has one value per sample time (a vector, e.g. `Variable(K)`); a signal in ℝᵖ has
a p × K matrix of them (e.g. `Variable(p, K)`), one column per sample time.
"""
abstract type Signal end

"""
    Signal(times, values; name = :x)

A piecewise-linear signal through `values` at `times`: see [`PiecewiseLinear`](@ref).
"""
Signal(times, values; name::Symbol = :x) = PiecewiseLinear(times, values; name)

"""
    PiecewiseLinear(times, values; name = :x)

Linear interpolation between samples, so continuous time. A concave predicate of it is smallest
over `[lo, hi]` at `lo`, `hi` or a sample time between them, which makes its robustness exact.
"""
struct PiecewiseLinear{E} <: Signal
    name::Symbol
    times::Vector{Float64}
    values::E
end
function PiecewiseLinear(times, values; name::Symbol = :x)
    length(times) >= 2 ||
        throw(ArgumentError("signal $name: interpolation needs two samples"))
    PiecewiseLinear(name, validated(times, values, name)...)
end

"""
    Sampled(times, values; name = :x)

A discrete-time signal, defined only at its sample times (discrete-time STL, as in stlpy).
"""
struct Sampled{E} <: Signal
    name::Symbol
    times::Vector{Float64}
    values::E
end
Sampled(times, values; name::Symbol = :x) = Sampled(name, validated(times, values, name)...)

function validated(times, values, name)
    issorted(times; lt = <=) || throw(ArgumentError("signal $name: times must increase"))
    count = size(values, 2) == 1 ? length(values) : size(values, 2)   # scalar or vector signal
    count == length(times) ||
        throw(ArgumentError("signal $name has $count values for $(length(times)) times"))
    collect(Float64, times), values
end

"""The k-th sample: an entry of a scalar signal, a column of a vector signal."""
sample(s::Signal, k) = size(s.values, 2) == 1 ? s.values[k] : s.values[:, k]

function (s::PiecewiseLinear)(t::Real)
    first(s.times) <= t <= last(s.times) ||
        throw(ArgumentError("time $t is outside the range of signal $(s.name)"))
    k = min(searchsortedlast(s.times, t), length(s.times) - 1)
    λ = (t - s.times[k]) / (s.times[k+1] - s.times[k])
    λ == 0 && return sample(s, k)   # at a sample time, no interpolation
    λ == 1 && return sample(s, k + 1)
    (1 - λ) * sample(s, k) + λ * sample(s, k + 1)
end
times(s::PiecewiseLinear, lo, hi) = [lo; filter(t -> lo < t < hi, s.times); hi]

function (s::Sampled)(t::Real)
    k = findfirst(==(t), s.times)
    k === nothing && throw(ArgumentError("signal $(s.name) has no sample at time $t"))
    sample(s, k)
end
function times(s::Sampled, lo, hi)
    first(s.times) <= lo && hi <= last(s.times) ||
        throw(ArgumentError("[$lo, $hi] is outside the range of signal $(s.name)"))
    filter(t -> lo <= t <= hi, s.times)
end

"""The times that decide a predicate of several signals over `[lo, hi]`: all of theirs, sorted."""
times(signals, lo, hi) = sort!(unique(t for s in signals for t in times(s, lo, hi)))
