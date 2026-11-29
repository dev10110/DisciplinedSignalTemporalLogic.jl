"""
Values over time, as numbers or a Convex.jl expression. A signal type implements

- `s(t)`: the value at time `t`;
- `times(s, lo, hi)`: the times in `[lo, hi]` that decide a predicate of `s` over that window.

A scalar signal has one value per sample time (a vector, e.g. `Variable(K)`); a signal in ℝᵖ has
a p × K matrix of them (e.g. `Variable(p, K)`), one column per sample time.
"""
abstract type AbstractSignal end

"""
    Signal(times, values; name = :x)
    Signal(times; dims = 1, name = :x)

A signal through `values` at `times`, linear between them, so in continuous time. A concave
predicate of it is smallest over `[lo, hi]` at `lo`, `hi` or a sample time between them, which
makes its robustness exact. Without `values`, they are a new Convex.jl variable, for a signal to
be designed: its k-th sample is `s.values[:, k]` (`s.values[k]` if `dims` is 1).
"""
struct Signal{E} <: AbstractSignal
    name::Symbol
    times::Vector{Float64}
    values::E
end
function Signal(times, values; name::Symbol = :x)
    length(times) >= 2 ||
        throw(ArgumentError("signal $name: interpolation needs two samples"))
    Signal(name, validated(times, values, name)...)
end
Signal(times; dims::Int = 1, name::Symbol = :x) = Signal(times, unknowns(times, dims); name)

"""A new variable for a signal's values at `times`: a vector if `dims` is 1, else a matrix."""
unknowns(times, dims::Int) =
    dims == 1 ? Convex.Variable(length(times)) : Convex.Variable(dims, length(times))

"""
    Sampled(times, values; name = :x)
    Sampled(times; dims = 1, name = :x)

A discrete-time signal, defined only at its sample times (discrete-time STL, as in stlpy).
Without `values`, they are a new Convex.jl variable, as for [`Signal`](@ref).
"""
struct Sampled{E} <: AbstractSignal
    name::Symbol
    times::Vector{Float64}
    values::E
end
Sampled(times, values; name::Symbol = :x) = Sampled(name, validated(times, values, name)...)
Sampled(times; dims::Int = 1, name::Symbol = :x) =
    Sampled(times, unknowns(times, dims); name)

function validated(times, values, name)
    issorted(times; lt = <=) || throw(ArgumentError("signal $name: times must increase"))
    count = size(values, 2) == 1 ? length(values) : size(values, 2)   # scalar or vector signal
    count == length(times) ||
        throw(ArgumentError("signal $name has $count values for $(length(times)) times"))
    collect(Float64, times), values
end

"""The k-th sample: an entry of a scalar signal, a column of a vector signal."""
sample(s::AbstractSignal, k) = size(s.values, 2) == 1 ? s.values[k] : s.values[:, k]

function (s::Signal)(t::Real)
    first(s.times) <= t <= last(s.times) ||
        throw(ArgumentError("time $t is outside the range of signal $(s.name)"))
    k = min(searchsortedlast(s.times, t), length(s.times) - 1)
    λ = (t - s.times[k]) / (s.times[k+1] - s.times[k])
    λ == 0 && return sample(s, k)   # at a sample time, no interpolation
    λ == 1 && return sample(s, k + 1)
    (1 - λ) * sample(s, k) + λ * sample(s, k + 1)
end
times(s::Signal, lo, hi) = [lo; filter(t -> lo < t < hi, s.times); hi]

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
