# Printing of normal forms: one node per line, drawn by AbstractTrees, with each node's curvature.
#
# Times in a node are relative to the time its nearest enclosing AtSomeTime, AtAllTimes or Until
# node is trying. For printing, those times are named τ₁, τ₂, … by depth, so a node is printed
# together with its depth: the time 1 under depth 2 prints as τ₂ + 1, and under depth 0 as 1.

"""A node with the number of chosen times around it, for printing."""
struct Printed
    node::Node
    depth::Int
end

AbstractTrees.children(p::Printed) = printed_children(p.node, p.depth)
printed_children(::Atom, depth::Int) = Printed[]
printed_children(n::Union{AllOf,AnyOf}, depth::Int) =
    [Printed(c, depth) for c in n.children]
printed_children(n::Union{AtSomeTime,AtAllTimes}, depth::Int) =
    [Printed(n.child, depth + 1)]
# Until chooses the switch time τ_{depth+1} for its rhs, and times τ_{depth+2} before it for its lhs.
printed_children(n::Union{UntilNode,ReleaseNode}, depth::Int) =
    [Printed(n.lhs, depth + 2), Printed(n.rhs, depth + 1)]

τ_name(depth::Int) = "τ" * join(Char(0x2080 + d) for d in reverse(digits(depth)))
function time_name(offset::Real, depth::Int)
    depth == 0 && return string(offset)   # at the top level, times are absolute
    offset == 0 && return τ_name(depth)
    "$(τ_name(depth)) + $offset"
end
function interval_name(w::Between, depth::Int)
    w.a == w.b && return "at $(time_name(w.a, depth))"
    "on [$(time_name(w.a, depth)), $(time_name(w.b, depth))]"
end

AbstractTrees.printnode(io::IO, p::Printed) = print(io, label(p.node, p.depth))

"""An argument of a predicate as printed: a signal by its name, anything else as it is."""
arg_name(a) = a isa AbstractSignal ? string(a.name) : repr(a)

# A predicate prints as its call, e.g. right_of(pos, 7), with ¬ before it when negated.
function Base.show(io::IO, h::Holds)
    negation = h.μ isa Negated ? "¬" : ""
    print(io, negation, nameof(h.μ), "(", join(arg_name.(h.args), ", "), ")")
end

"""A node's line in the tree drawing, at `depth`."""
label(n::Atom, depth::Int) = "Atom $(n.holds) $(interval_name(n.interval, depth))"
label(
    n::Union{AtSomeTime,AtAllTimes},
    depth::Int,
) = "$(nameof(typeof(n))) $(τ_name(depth + 1)) $(interval_name(n.window, depth))"
function label(n::Union{UntilNode,ReleaseNode}, depth::Int)
    switch = "$(τ_name(depth + 1)) $(interval_name(n.window, depth))"
    before = "$(τ_name(depth + 2)) on [$(time_name(n.window.a, depth)), $(τ_name(depth + 1))]"
    "$(nameof(typeof(n))) $switch, $before"
end
label(n::Node, depth::Int) = string(nameof(typeof(n)))

"""The lines of the tree drawing of `n`, one per node in pre-order."""
treelines(n::Node) =
    split(chomp(sprint(io -> print_tree(io, Printed(n, 0); maxdepth = typemax(Int)))), '\n')

# A normal form prints as its tree with the curvature of each node's robustness in a column,
# named as in Convex.jl (ConcaveVexity prints as Concave).
function Base.show(io::IO, ::MIME"text/plain", root::Node)
    lines = treelines(root)
    nodes = (p.node for p in PreOrderDFS(Printed(root, 0)))
    width = maximum(textwidth, lines) + 3
    name(n) = chopsuffix(string(nameof(typeof(curvature(n)))), "Vexity")
    join(io, (rpad(l, width) * name(n) for (l, n) in zip(lines, nodes)), '\n')
end
