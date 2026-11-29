# The robustness of a node that holds when one of its children does (AnyOf, AtSomeTime, the switch
# time of an Until) is the best of its children's: a choice.

"""
    Choice(options)

The best of `options`, scalar Convex.jl expressions. By default it is Convex.jl's max, so convex.
Given a big-M constant `M` (by `robustness(spec; M)`), it picks one option by its `weights`
instead (binary, between 0 and 1, summing to 1): it is then at most each option plus M(1 − its
weight), which is concave, so fit to be maximised by a mixed-integer solver or
[`ConvexConcave`](@ref).
"""
mutable struct Choice <: Convex.AbstractExpr
    children::Vector{Convex.AbstractExpr}
    size::Tuple{Int,Int}
    weights::Convex.Variable
    M::Union{Nothing,Float64}   # nothing: Convex.jl's max
end
function Choice(options::Vector)
    exprs = Convex.AbstractExpr[
        o isa Convex.AbstractExpr ? o : Convex.constant(o) for o in options
    ]
    Choice(exprs, (1, 1), Convex.Variable(length(options), Convex.BinVar), nothing)
end

"""The best of `values` (or of `a` and `b`): a number on recorded data, else a [`Choice`](@ref)."""
function best_of(values::Vector)
    all(v -> v isa Real, values) && return maximum(values)
    length(values) == 1 && return only(values)
    Choice(values)
end
best_of(a, b) = best_of([a, b])

"""The choices in Convex.jl expressions or constraints, each once."""
choices_in(roots...) =
    unique(objectid, Choice[e for root in roots for e in PreOrderDFS(root) if e isa Choice])

Convex.head(io::IO, ::Choice) = print(io, "choice")
Base.sign(::Choice) = Convex.NoSign()
Convex.monotonicity(c::Choice) = ntuple(_ -> Convex.Nondecreasing(), length(c.children))
Convex.curvature(c::Choice) =
    c.M === nothing ? Convex.ConvexVexity() : Convex.ConcaveVexity()
Convex.evaluate(c::Choice) = maximum(Convex.evaluate, c.children)

function Convex.new_conic_form!(context::Convex.Context, c::Choice)
    t = Convex.Variable()
    if c.M === nothing   # the max: at least every option
        constraints = [t >= option for option in c.children]
    else                 # one option: at most option i + M(1 − weight i)
        z = c.weights
        slack(i) = c.M * (1 - z[i])
        constraints = Convex.Constraint[
            t <= option + slack(i) for (i, option) in enumerate(c.children)
        ]
        append!(constraints, [sum(z) == 1, z >= 0, z <= 1])
    end
    foreach(constraint -> Convex.add_constraint!(context, constraint), constraints)
    Convex.conic_form!(context, t)
end
