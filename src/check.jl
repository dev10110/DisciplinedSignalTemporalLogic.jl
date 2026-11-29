abstract type Direction end
struct Synthesis <: Direction end       # maximise robustness: needs it concave
struct Falsification <: Direction end   # minimise robustness: needs it convex

"""How hard optimising robustness is, easiest first. A node is as hard as its hardest part."""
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
    out = h.μ((Convex.Variable(dim(s)) for s in h.signals)...)
    out isa Real && return :affine
    out isa Convex.AbstractExpr && size(out) == (1, 1) ||
        throw(ArgumentError("predicate $(pname(h.μ)) must return a scalar"))
    VEXITY[typeof(Convex.vexity(out))]
end

"""The tag of node `n` for direction `d`."""
function tag end
child_tags(n, d) = [tag(c, d) for c in children(n)]

# Synthesis maximises robustness. A min (AllOf, EveryTime) of concave terms stays concave;
# a max (AnyOf, SomeTime) needs a discrete choice of which term to maximise.
tag(n::Atom, ::Synthesis) =
    curvature(n.holds) in (:affine, :concave) ? TagConvex : TagNonconvex
tag(n::MinNode, d::Synthesis) = maximum(child_tags(n, d))
tag(n::MaxNode, d::Synthesis) = max(TagMixedInteger, child_tags(n, d)...)

# Falsification minimises robustness. A max of convex terms stays convex; a min splits into one
# independent subproblem per term (and per time, for an atom over a window).
function tag(n::Atom, ::Falsification)
    curvature(n.holds) in (:affine, :convex) || return TagNonconvex
    n.when.lo == n.when.hi ? TagConvex : TagDecomposable
end
tag(n::MinNode, d::Falsification) = max(TagDecomposable, child_tags(n, d)...)
function tag(n::MaxNode, d::Falsification)
    t = maximum(child_tags(n, d))
    t == TagConvex ? TagConvex : max(TagMixedInteger, t)
end

"""
Whether a spec is disciplined for `direction`: its `tag`, and unless that is Convex, the
`offender`, the first node (in pre-order) responsible for it. `root` is the spec's normal form.
"""
struct Report
    direction::Direction
    tag::Tag
    offender::Union{Nothing,Node}
    root::Node
end

"""
    check(spec, direction) -> Report

Whether `spec` (a `Formula` or a normal-form `Node`) is disciplined for `Synthesis()` or
`Falsification()`, and if not, which subformula is responsible.
"""
check(spec::Formula, d::Direction) = check(normal_form(spec), d)
function check(root::Node, d::Direction)
    t = tag(root, d)
    Report(d, t, t == TagConvex ? nothing : offender(root, d, t), root)
end

"""The first node below `n` with tag `t` whose children all have lower tags."""
function offender(n, d, t)
    i = findfirst(c -> tag(c, d) == t, children(n))
    i === nothing ? n : offender(children(n)[i], d, t)
end

"""One sentence naming the offender's source formula, e.g. "Eventually over [2, 6] is MixedInteger for Synthesis."."""
function message(r::Report)
    direction = string(nameof(typeof(r.direction)))
    r.offender === nothing && return "Convex for $direction."
    curv = r.offender isa Atom ? " (its predicate is $(curvature(r.offender.holds)))" : ""
    "$(describe(r.offender.source)) is $(tagname(r.tag)) for $direction$curv."
end
describe(φ::Holds) = label(φ)
describe(φ::Not) = "Not " * describe(φ.arg)
describe(φ::Formula) =
    string(nameof(typeof(φ))) *
    (hasproperty(φ, :when) ? " over [$(fmt(φ.when.a)), $(fmt(φ.when.b))]" : "")

struct NotDisciplinedError <: Exception
    report::Report
end
Base.showerror(io::IO, e::NotDisciplinedError) =
    print(io, "NotDisciplinedError: ", message(e.report), "\n", e.report)
