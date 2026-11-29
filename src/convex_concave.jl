"""
    ConvexConcave(optimizer; iterations = 50)

Maximises robustness with choices (from `robustness(spec; M)`) locally, with a convex `optimizer`,
in place of a mixed-integer one: `solve!(problem, ConvexConcave(optimizer))`. It solves the
relaxation, with each choice's weights between 0 and 1, then repeatedly fixes each choice to its
best option at the current solution and solves the resulting concave problem, until the
robustness stops improving. Each step is at least as good as the last, and each is one convex
solve, so it scales where branch and bound does not, but the result need not be the best.
"""
struct ConvexConcave
    optimizer::Any
    iterations::Int
end
ConvexConcave(optimizer; iterations::Int = 50) = ConvexConcave(optimizer, iterations)

function Convex.solve!(p::Convex.Problem, b::ConvexConcave; kw...)
    exprs = (e for root in Any[p.objective, p.constraints...] for e in PreOrderDFS(root))
    choices = unique(objectid, Choice[e for e in exprs if e isa Choice && e.M !== nothing])
    gain() = p.head == :maximize ? p.optval : -p.optval   # larger is better
    foreach(c -> Convex.vartype!(c.weights, Convex.ContVar), choices)
    try
        Convex.solve!(p, b.optimizer; silent = true)   # the relaxation, as a start
        previous = -Inf
        for _ = 1:b.iterations
            for c in choices   # each choice: its best option now
                values = [Convex.evaluate(option) for option in c.children]
                Convex.fix!(c.weights, Float64.(eachindex(values) .== argmax(values)))
            end
            Convex.solve!(p, b.optimizer; kw...)
            gain() <= previous + 1e-6 && break
            previous = gain()
        end
    finally   # back to binary choices, free to be made again
        foreach(
            c -> (Convex.free!(c.weights); Convex.vartype!(c.weights, Convex.BinVar)),
            choices,
        )
    end
    p
end
