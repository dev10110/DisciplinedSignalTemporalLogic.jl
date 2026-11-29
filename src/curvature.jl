const VEXITY = Dict(
    Convex.ConstVexity => :affine,
    Convex.AffineVexity => :affine,
    Convex.ConcaveVexity => :concave,
    Convex.ConvexVexity => :convex,
    Convex.NotDcp => :neither,
)

"""
Curvature of a predicate in the signal values (`:affine`, `:concave`, `:convex` or `:neither`),
from Convex.jl's DCP analysis of μ applied to placeholder variables.
"""
function curvature(h::Holds)
    out = h.μ((Convex.Variable(size(s.values, 1)) for s in h.signals)...)
    out isa Real && return :affine
    out isa Convex.AbstractExpr && size(out) == (1, 1) ||
        throw(ArgumentError("predicate $(nameof(h.μ)) must return a scalar"))
    VEXITY[typeof(Convex.vexity(out))]
end

# The curvature of a node's robustness, by Convex.jl's DCP rules: a min (AllOf, EveryTime, an
# atom over a window) is concave when every part is concave or affine; a max (AnyOf, SomeTime)
# is convex when every part is convex or affine. Concave robustness can be maximised (synthesis),
# convex robustness minimised (falsification).
min_of(cs) = all(in((:affine, :concave)), cs) ? :concave : :neither
max_of(cs) = all(in((:affine, :convex)), cs) ? :convex : :neither
curvature(n::Atom) =
    n.when.lo == n.when.hi ? curvature(n.holds) : min_of([curvature(n.holds)])
curvature(n::Union{AllOf,EveryTime}) = min_of(curvature.(children(n)))
curvature(n::Union{AnyOf,SomeTime}) = max_of(curvature.(children(n)))
