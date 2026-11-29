"""
    robustness(spec; at = 0)

The robustness of `spec` at time `at`, as a Convex.jl expression in its signals' values (a number
on recorded data). Maximise it for synthesis, minimise it for falsification: Convex.jl's DCP rules
decide whether that is a convex problem, and `normal_form(spec)` shows each subformula's
curvature. Each predicate is checked at the times its signals say decide it (see [`Signal`](@ref)),
so for piecewise-linear signals concave robustness is exact in continuous time.
"""
function robustness(spec::Formula; at::Real = 0)
    root = normal_form(spec)
    signals = unique(s for a in atoms(root) for s in a.holds.signals)
    robustness(root, Bindings([at]), signals)
end

"""The values chosen so far for τ₀, τ₁, … while computing robustness."""
struct Bindings
    values::Vector{Float64}   # values[k + 1] is τₖ
end
(τs::Bindings)(t::Time) = τs.values[t.τ+1] + t.offset   # the number a Time stands for
bind(τs::Bindings, value) = Bindings([τs.values; value])   # entering a binder: one more τ

# `signals` are all the spec's signals, whose times a quantified τ ranges over. Julia's minimum
# and maximum work on Convex.jl expressions too (through its min and max atoms) and leave a
# single value as it is, so an atom at one time keeps its predicate's curvature.
times(i::Interval, τs, signals) = times(signals, τs(i.lo), τs(i.hi))

function robustness(n::Atom, τs, signals)
    μ_at(t) = n.holds.μ((s(t) for s in n.holds.signals)...)
    minimum(μ_at, times(n.when, τs, n.holds.signals))
end
robustness(n::AllOf, τs, signals) = minimum(c -> robustness(c, τs, signals), n.children)
robustness(n::AnyOf, τs, signals) = maximum(c -> robustness(c, τs, signals), n.children)
robustness(n::EveryTime, τs, signals) =
    minimum(t -> robustness(n.child, bind(τs, t), signals), times(n.window, τs, signals))
robustness(n::SomeTime, τs, signals) =
    maximum(t -> robustness(n.child, bind(τs, t), signals), times(n.window, τs, signals))
