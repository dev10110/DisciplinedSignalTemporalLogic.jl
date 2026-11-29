# Printing of normal forms (one node per line, drawn by AbstractTrees) and of reports
# (the same tree with each node's tag in a column).

AbstractTrees.children(n::Node) = children(n)
AbstractTrees.printnode(io::IO, n::Node) = print(io, headline(n))

show_instant(i::Instant) =
    i.anchor == 0 ? fmt(i.offset) :
    "τ" * subscript(i.anchor) * (i.offset == 0 ? "" : " + " * fmt(i.offset))
Base.show(io::IO, s::Span) =
    s.lo == s.hi ? print(io, "at ", show_instant(s.lo)) :
    print(io, "on [", show_instant(s.lo), ", ", show_instant(s.hi), "]")

headline(n::Atom) = "Atom " * label(n.holds) * " $(n.when)"
headline(n::Union{SomeTime,EveryTime}) =
    "$(nameof(typeof(n))) τ$(subscript(n.anchor)) $(n.window)"
headline(n::Node) = string(nameof(typeof(n)))

"""The lines of the tree drawing of `n`, one per node in pre-order."""
treelines(n::Node) =
    split(chomp(sprint(io -> print_tree(io, n; maxdepth = typemax(Int)))), '\n')
Base.show(io::IO, ::MIME"text/plain", n::Node) = join(io, treelines(n), '\n')

function Base.show(io::IO, ::MIME"text/plain", r::Report)
    tag, lines, nodes =
        tags(r.root, r.direction), treelines(r.root), collect(PreOrderDFS(r.root))
    width = maximum(textwidth, lines) + 3
    marker(n) = n === r.offender ? "   ← " * r.message : ""
    join(
        io,
        (rpad(l, width) * tagname(tag[n]) * marker(n) for (l, n) in zip(lines, nodes)),
        '\n',
    )
end
Base.show(io::IO, r::Report) = show(io, MIME"text/plain"(), r)
