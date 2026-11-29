"""A window from `a` to `b` after now, with `0 ≤ a ≤ b`."""
struct Between
    a::Float64
    b::Float64
    function Between(a, b)
        0 <= a <= b || throw(ArgumentError("Between needs 0 ≤ a ≤ b, got [$a, $b]"))
        new(a, b)
    end
end

"""A time `offset` after the variable of binder `anchor` (0 = the root, i.e. absolute time)."""
struct Instant
    anchor::Int
    offset::Float64
end
struct Span
    lo::Instant
    hi::Instant
end

shift(i::Instant, d::Real) = Instant(i.anchor, i.offset + d)
window(now::Instant, I::Between) = Span(shift(now, I.a), shift(now, I.b))

"""
Sorted check times of `span`: its endpoints plus every time of `grid` strictly between them.
`env[k]` is the time bound to anchor k (anchor 0 is absolute time).
"""
function checktimes(span::Span, env, grid)
    value(i::Instant) = (i.anchor == 0 ? 0.0 : env[i.anchor]) + i.offset
    lo, hi = value(span.lo), value(span.hi)
    unique!(sort!([lo; filter(t -> lo < t < hi, grid); hi]))
end

fmt(x::Real) = isinteger(x) ? string(Int(x)) : string(x)
