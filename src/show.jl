# Printing of normal forms: one node per line, drawn by AbstractTrees, with each node's curvature.

AbstractTrees.children(n::Node) = children(n)
AbstractTrees.printnode(io::IO, n::Atom) = print(
    io,
    "Atom ",
    nameof(n.holds.μ),
    "(",
    join((s.name for s in n.holds.signals), ", "),
    ") ",
    n.when,
)
AbstractTrees.printnode(io::IO, n::Union{SomeTime,EveryTime}) =
    print(io, nameof(typeof(n)), " τ", subscript(n.var), " ", n.window)
AbstractTrees.printnode(io::IO, n::Node) = print(io, nameof(typeof(n)))

function Base.show(io::IO, i::Instant)
    i.var == 0 && return print(io, i.offset)   # τ₀ + offset is printed as the offset
    print(io, "τ", subscript(i.var))
    i.offset == 0 || print(io, " + ", i.offset)
end
function Base.show(io::IO, s::Span)
    s.lo == s.hi && return print(io, "at ", s.lo)
    print(io, "on [", s.lo, ", ", s.hi, "]")
end
subscript(k) = join(Char(0x2080 + d) for d in reverse(digits(k)))

"""The lines of the tree drawing of `n`, one per node in pre-order."""
treelines(n::Node) =
    split(chomp(sprint(io -> print_tree(io, n; maxdepth = typemax(Int)))), '\n')

# A normal form prints as its tree with the curvature of each node's robustness in a column,
# named as in Convex.jl (ConcaveVexity prints as Concave).
function Base.show(io::IO, ::MIME"text/plain", root::Node)
    lines = treelines(root)
    width = maximum(textwidth, lines) + 3
    name(n) = chopsuffix(string(nameof(typeof(curvature(n)))), "Vexity")
    join(io, (rpad(l, width) * name(n) for (l, n) in zip(lines, PreOrderDFS(root))), '\n')
end

# A negated predicate is named after the predicate it negates.
Base.nameof(n::Negated) = Symbol("¬", nameof(n.μ))
