"""A window from `a` to `b` after now, with `0 ≤ a ≤ b`."""
struct Between
    a::Float64
    b::Float64
    Between(a, b) =
        0 <= a <= b ? new(a, b) :
        throw(ArgumentError("Between needs 0 ≤ a ≤ b, got [$a, $b]"))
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
resolve(i::Instant, env) = (i.anchor == 0 ? 0.0 : env[i.anchor]) + i.offset

"""Sorted check times of `[lo, hi]`: its endpoints plus every breakpoint of `T` strictly inside."""
checktimes(lo, hi, T) = unique!(sort!([lo; filter(t -> lo < t < hi, T); hi]))

fmt(x::Real) = isinteger(x) ? string(Int(x)) : string(x)
