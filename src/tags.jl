"""How hard maximising a node's robustness is, easiest first."""
@enum Tag TagConvex TagDecomposable TagMixedInteger TagNonconvex
tagname(t::Tag) = chopprefix(string(t), "Tag")

const VEXITY = Dict(
    Convex.ConstVexity => :affine,
    Convex.AffineVexity => :affine,
    Convex.ConcaveVexity => :concave,
    Convex.ConvexVexity => :convex,
    Convex.NotDcp => :nonconvex,
)

"""Curvature of a predicate (`:affine`, `:concave`, `:convex` or `:nonconvex`), from Convex.jl's DCP analysis."""
function curvature(h::Holds)
    out = h.μ((Convex.Variable(size(s.values, 1)) for s in h.signals)...)
    out isa Real && return :affine
    out isa Convex.AbstractExpr && size(out) == (1, 1) ||
        throw(ArgumentError("predicate $(nameof(h.μ)) must return a scalar"))
    VEXITY[typeof(Convex.vexity(out))]
end


# Every normal form is maximised (for falsification, that of ¬spec), so one set of rules serves
# both directions.
tag(n::Atom) = curvature(n.holds) in (:affine, :concave) ? TagConvex : TagNonconvex

# A max (AnyOf, SomeTime) of convex problems decomposes: solve one per branch (or per time on
# the grid) and keep the best.
tag(n::Union{AnyOf,SomeTime}) = max(TagDecomposable, maximum(tag, children(n)))

# A min (AllOf, EveryTime) of concave terms stays concave, but a min over branches needs all of
# its choices made jointly, i.e. integer variables.
function tag(n::Union{AllOf,EveryTime})
    t = maximum(tag, children(n))
    t == TagDecomposable ? TagMixedInteger : t
end

"""
    tag(spec, direction)

How hard optimising the robustness of `spec` is for `Synthesis()` or `Falsification()`.
`normal_form(spec, direction)` shows the tag of every node.
"""
tag(spec::Formula, d::Direction) = tag(normal_form(spec, d))

"""The first node (pre-order) that has the root's tag while all its children are lower."""
function offender(n::Node, t = tag(n))
    i = findfirst(c -> tag(c) == t, children(n))
    i === nothing ? n : offender(children(n)[i], t)
end
