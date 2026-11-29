"""
    compile(spec, Synthesis()) -> (ρ, constraints)

A Convex.jl variable ρ and constraints making ρ a lower bound on the robustness of `spec`, equal
to it when ρ is maximised. Throws `NotDisciplinedError` unless `spec` is Convex for synthesis.
"""
function compile(spec, dir::Synthesis)
    report = check(spec, dir)
    report.tag == TagConvex || throw(NotDisciplinedError(report))
    ρ = Convex.Variable()
    ρ, mapreduce(a -> [ρ <= g(a.holds, t) for t in checktimes(a)], vcat, atoms(report.root))
end
compile(spec, ::Falsification) = error("compile for Falsification is not implemented yet")

"""Value of the predicate at time `t`, on signals `S`."""
g(h::Holds, t, S = h.signals) = h.μ((s(t) for s in S)...)

"""
Check times of an atom with an absolute span: its endpoints and its signals' breakpoints between
them. Exact for piecewise-linear signals: between two check times every signal is affine in t,
so a concave predicate attains its minimum at one of them.
"""
checktimes(a::Atom) = checktimes(
    resolve(a.when.lo, ()),
    resolve(a.when.hi, ()),
    reduce(vcat, s.times for s in a.holds.signals),
)
