abstract type Backend end
struct ConvexBackend <: Backend end   # the only back end in version 1

"""Highest tag `backend` accepts for `dir`."""
accepts(::ConvexBackend, ::Synthesis) = TagConvex
accepts(b::Backend, d::Direction) =
    error("compile for $(dirname(d)) with $(nameof(typeof(b))) is not implemented yet")

"""
    compile(spec, dir, backend = ConvexBackend()) -> (ρ, constraints)

A Convex.jl variable ρ and constraints making ρ a lower bound on the robustness of `spec`.
Throws `NotDisciplinedError` if `spec` is not disciplined enough for `backend`.
"""
function compile(spec, dir::Direction, backend::Backend = ConvexBackend())
    r = check(spec, dir)
    r.tag <= accepts(backend, dir) || throw(NotDisciplinedError(r))
    ρ = Convex.Variable()
    ρ,
    reduce(
        vcat,
        (first(encode(a, a.holds.signals, ρ, dir, backend)) for a in atoms(r.root)),
    )
end

"""Value of the predicate at time `t`, on signals `S`."""
g(h::Holds, t, S = h.signals) = h.μ((s(t) for s in S)...)

"""Constraints ρ ≤ g(t) at every check time of an absolute atom; exact for piecewise-linear signals."""
function encode(a::Atom, S::Vector{Signal}, ρ, ::Synthesis, ::ConvexBackend)
    ts = checktimes(
        resolve(a.when.lo, ()),
        resolve(a.when.hi, ()),
        reduce(vcat, s.times for s in S),
    )
    [ρ <= g(a.holds, t, S) for t in ts], Exact
end
