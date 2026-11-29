"""
Curvature of a predicate in the signal values, as Convex.jl's vexity (`AffineVexity()`,
`ConcaveVexity()`, `ConvexVexity()`, …, `NotDcp()`) of μ applied to placeholder variables.
"""
function curvature(h::Holds)
    placeholder(s) = Convex.Variable(size(s(first(s.times)))...)   # shaped like a value of s
    out = h.μ((placeholder(s) for s in h.signals)...)
    out isa Real && return Convex.ConstVexity()
    out isa Convex.AbstractExpr && size(out) == (1, 1) ||
        throw(ArgumentError("predicate $(nameof(h.μ)) must return a scalar"))
    Convex.vexity(out)
end

# The curvature of a node's robustness, by Convex.jl's DCP rules: a min (AllOf, AtAllTimes, an
# atom over a window) is concave when every part is concave or affine; a max (AnyOf, AtSomeTime)
# is convex when every part is convex or affine. Concave robustness can be maximised (synthesis),
# convex robustness minimised (falsification).
const ConcaveOrAffine = Union{Convex.ConstVexity,Convex.AffineVexity,Convex.ConcaveVexity}
const ConvexOrAffine = Union{Convex.ConstVexity,Convex.AffineVexity,Convex.ConvexVexity}
function curvature(n::Atom)
    n.interval.a == n.interval.b && return curvature(n.holds)   # at a point: the predicate's own
    curvature(n.holds) isa ConcaveOrAffine || return Convex.NotDcp()
    Convex.ConcaveVexity()
end

function curvature(n::Union{AllOf,AtAllTimes})
    all(c -> curvature(c) isa ConcaveOrAffine, children(n)) || return Convex.NotDcp()
    Convex.ConcaveVexity()
end

function curvature(n::Union{AnyOf,AtSomeTime})
    all(c -> curvature(c) isa ConvexOrAffine, children(n)) || return Convex.NotDcp()
    Convex.ConvexVexity()
end

# Until is a max over switch times of a min, and Release a min of a max: neither in general.
curvature(::Union{UntilNode,ReleaseNode}) = Convex.NotDcp()
