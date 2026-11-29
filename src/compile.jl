"""
    compile(spec, Synthesis()) -> (ρ, constraints)

A Convex.jl variable ρ and constraints making ρ a lower bound on the robustness of `spec`, equal
to it when ρ is maximised. Throws `NotDisciplinedError` unless `spec` is Convex for synthesis.
"""
function compile(spec::Formula, d::Synthesis)
    root = normal_form(spec, d)
    tag(root) == TagConvex || throw(NotDisciplinedError(d, offender(root), root))
    ρ = Convex.Variable()
    constraints(a) = [ρ <= g(a.holds, t) for t in checktimes(a.when, (), signal_times(a))]
    ρ, mapreduce(constraints, vcat, atoms(root))
end
compile(spec, ::Falsification) = error("compile for Falsification is not implemented yet")

"""Value of the predicate at time `t`, with each signal's value at `t` passed through `read`."""
g(h::Holds, t, read = identity) = h.μ((read(s(t)) for s in h.signals)...)

"""
All breakpoints of an atom's signals. Checking an absolute atom at these (inside its span) and
at its endpoints is exact: between two such times every signal is affine in t, so a concave
predicate attains its minimum at one of them.
"""
signal_times(a::Atom) = reduce(vcat, s.times for s in a.holds.signals)

"""Thrown by `compile` for a spec that is not Convex for `direction`; `offender` is the first node
of the normal form `root` responsible, and its `source` is the subformula the user wrote."""
struct NotDisciplinedError <: Exception
    direction::Direction
    offender::Node
    root::Node
end
