# Printing of normal forms: one node per line, drawn by AbstractTrees, with each node's curvature.

AbstractTrees.children(n::Node) = children(n)
AbstractTrees.printnode(io::IO, n::Atom) = print(
    io,
    "Atom ",
    nameof(n.holds.μ),
    "(",
    join((s.name for s in n.holds.signals), ", "),
    ") ",
    n.interval,
)
AbstractTrees.printnode(io::IO, n::Union{AtSomeTime,AtAllTimes}) =
    print(io, nameof(typeof(n)), " ", n.ref_time, " ", n.window)
AbstractTrees.printnode(io::IO, n::Node) = print(io, nameof(typeof(n)))

# Reference times print as τ₁, τ₂, … by depth, numbered once per tree (see `treelines`).
function Base.show(io::IO, r::ReferenceTime)
    k = get(get(io, :numbers, Dict()), r, nothing)
    k === nothing && return print(io, r.name)   # outside a tree: its unique name
    print(io, "τ", join(Char(0x2080 + d) for d in reverse(digits(k))))
end
function Base.show(io::IO, τ::RelativeTime)
    τ.ref_time == START && return print(io, τ.offset)   # τ₀ + offset is printed as the offset
    print(io, τ.ref_time)
    τ.offset == 0 || print(io, " + ", τ.offset)
end
function Base.show(io::IO, s::Interval)
    s.lo == s.hi && return print(io, "at ", s.lo)
    print(io, "on [", s.lo, ", ", s.hi, "]")
end

"""The lines of the tree drawing of `n`, one per node in pre-order."""
function treelines(n::Node)
    context(io) = IOContext(io, :numbers => numbers(n))
    split(chomp(sprint(io -> print_tree(context(io), n; maxdepth = typemax(Int)))), '\n')
end

"""Each reference time's number: its depth, so sibling subtrees reuse τ₁, τ₂, … as loops reuse `i`."""
function numbers(n::Node, depth = 0, found = Dict{ReferenceTime,Int}())
    if n isa Union{AtSomeTime,AtAllTimes}
        depth += 1
        found[n.ref_time] = depth
    end
    foreach(c -> numbers(c, depth, found), children(n))
    found
end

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
