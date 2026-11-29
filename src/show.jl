# Printing of normal forms (one node per line, drawn by AbstractTrees, with each node's tag)
# and of `NotDisciplinedError`.

AbstractTrees.children(n::Node) = children(n)
AbstractTrees.printnode(io::IO, n::Atom) =
    print(io, "Atom ", describe(n.holds), " ", n.when)
AbstractTrees.printnode(io::IO, n::Union{SomeTime,EveryTime}) =
    print(io, nameof(typeof(n)), " τ", subscript(n.anchor), " ", n.window)
AbstractTrees.printnode(io::IO, n::Node) = print(io, nameof(typeof(n)))

Base.show(io::IO, i::Instant) =
    i.anchor == 0 ? print(io, fmt(i.offset)) :
    print(io, "τ", subscript(i.anchor), i.offset == 0 ? "" : " + " * fmt(i.offset))
Base.show(io::IO, s::Span) =
    s.lo == s.hi ? print(io, "at ", s.lo) : print(io, "on [", s.lo, ", ", s.hi, "]")
subscript(k) = join(Char(0x2080 + d) for d in reverse(digits(k)))

"""The lines of the tree drawing of `n`, one per node in pre-order."""
treelines(n::Node) =
    split(chomp(sprint(io -> print_tree(io, n; maxdepth = typemax(Int)))), '\n')

"""The tree of `root` with each node's tag in a column, and `← here` beside `offender`."""
function print_tagged(io::IO, root::Node, offender = nothing)
    lines = treelines(root)
    width = maximum(textwidth, lines) + 3
    row(l, n) =
        rpad(l, width) * rpad(tagname(tag(n)), 15) * (n === offender ? "← here" : "")
    join(io, (rstrip(row(l, n)) for (l, n) in zip(lines, PreOrderDFS(root))), '\n')
end
Base.show(io::IO, ::MIME"text/plain", root::Node) = print_tagged(io, root)

function Base.showerror(io::IO, e::NotDisciplinedError)
    n = e.offender
    curvature_note = n isa Atom ? " (its predicate is $(curvature(n.holds)))" : ""
    direction = nameof(typeof(e.direction))
    println(
        io,
        "NotDisciplinedError: $(describe(n.source)) is $(tagname(tag(n))) for $direction$curvature_note.",
    )
    print_tagged(io, e.root, n)
end

"""How a subformula is named in messages, e.g. "Eventually over [2, 6]"."""
describe(φ::Holds) = "$(nameof(φ.μ))(" * join((s.name for s in φ.signals), ", ") * ")"
describe(φ::Not) = "Not " * describe(φ.arg)
describe(φ::Formula) =
    string(nameof(typeof(φ))) *
    (hasproperty(φ, :when) ? " over [$(fmt(φ.when.a)), $(fmt(φ.when.b))]" : "")

# A negated predicate is named after the predicate it negates.
Base.nameof(n::Negated) = Symbol("¬", nameof(n.μ))
