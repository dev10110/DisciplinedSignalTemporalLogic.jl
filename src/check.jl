abstract type Direction end
struct Synthesis <: Direction end       # maximise robustness: needs it concave
struct Falsification <: Direction end   # minimise robustness: needs it convex

@enum Tag TagConvex TagDecomposable TagMixedInteger TagNonconvex   # ordered; join = max
@enum Guarantee Exact Sufficient Necessary
tagname(t::Tag) = chopprefix(string(t), "Tag")

struct Report
    direction::Direction
    tag::Tag
    guarantee::Guarantee
    offender::Union{Nothing,Node}
    path::Vector{Int}          # child indices from the root to the offender
    message::String
    root::Node
end
struct NotDisciplinedError <: Exception
    report::Report
end
Base.showerror(io::IO, e::NotDisciplinedError) =
    print(io, "NotDisciplinedError: ", e.report.message, "\n", e.report)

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
    out isa Convex.AbstractExpr &&
        size(out) == (1, 1) &&
        return VEXITY[typeof(Convex.vexity(out))]
    throw(ArgumentError("predicate $(pname(h.μ)) must return a scalar"))
end

rule(n::Atom, ::Synthesis, _) =
    curvature(n.holds) in (:affine, :concave) ? TagConvex : TagNonconvex
rule(n::Atom, ::Falsification, _) =
    curvature(n.holds) in (:affine, :convex) ?
    (n.when.lo == n.when.hi ? TagConvex : TagDecomposable) : TagNonconvex
rule(::MinNode, ::Synthesis, ts) = maximum(ts)
rule(::MaxNode, ::Synthesis, ts) = max(TagMixedInteger, ts...)
rule(::MinNode, ::Falsification, ts) = max(TagDecomposable, ts...)
rule(::MaxNode, ::Falsification, ts) =
    all(==(TagConvex), ts) ? TagConvex : max(TagMixedInteger, ts...)

"""Tag of every node of `root` for `dir`."""
function tags(root::Node, dir::Direction)
    memo = IdDict{Node,Tag}()
    walk(n) = get!(() -> rule(n, dir, map(walk, children(n))), memo, n)
    walk(root)
    memo
end

"""
    check(spec, dir::Direction) -> Report

Whether `spec` (a `Formula` or `Node`) is disciplined for `dir`, and if not the first node responsible.
"""
check(spec::Formula, dir::Direction) = check(normal_form(spec), dir)
function check(root::Node, dir::Direction)
    tg = tags(root, dir)
    t = tg[root]
    off, path = t == TagConvex ? (nothing, Int[]) : offender(root, tg, t)
    Report(dir, t, guarantee(root, dir), off, path, message(off, t, dir), root)
end

guarantee(_, ::Synthesis) = Exact
guarantee(root, ::Falsification) =
    all(a -> a.when.lo == a.when.hi || curvature(a.holds) == :affine, atoms(root)) ? Exact :
    Necessary

"""First node in pre-order with tag `t` whose children all have lower tags, and its path."""
function offender(n, tg, t, path = Int[])
    i = findfirst(c -> tg[c] == t, children(n))
    i === nothing ? (n, path) : offender(children(n)[i], tg, t, [path; i])
end

dirname(d::Direction) = string(nameof(typeof(d)))
describe(φ::Holds) = label(φ)
describe(φ::Not) = "Not " * describe(φ.arg)
describe(φ::Formula) =
    string(nameof(typeof(φ))) *
    (hasproperty(φ, :when) ? " over [$(fmt(φ.when.a)), $(fmt(φ.when.b))]" : "")
reason(n, t) =
    t == TagMixedInteger ? "needs a discrete choice" :
    t == TagDecomposable ? "splits into independent subproblems" :
    "has a $(curvature(n.holds)) predicate"
message(::Nothing, t, dir) = "Convex for $(dirname(dir))."
message(n, t, dir) =
    "$(describe(n.source)) $(reason(n, t)) ($(tagname(t))) for $(dirname(dir))."
