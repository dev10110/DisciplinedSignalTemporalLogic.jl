# DisciplinedSTL.jl: Design

Nov 28, 2026 · @Dev

DisciplinedSTL.jl lets users write any STL specification as plain Julia values and get its robustness as a Convex.jl expression. Maximising it synthesises signals that satisfy the spec; minimising it falsifies the spec. As for any Convex.jl expression, its curvature decides which of the two is a convex problem, and the normal form shows, node by node, where that curvature comes from.

## Goals and principles

The library is a thin layer: it owns the STL syntax and the translation of robustness into min and max, and hands everything numerical, including the convexity check, to Convex.jl.

- **Any STL in:** every STL operator, including or, implication and until, can be written, stored and combined. Restrictions apply only when solving, never when writing.
- **Checked on demand:** any formula can show, at any time, the curvature of its robustness and of every subformula's, so it is clear whether it can be maximised, minimised, or neither, and which node decides that.
- **Textbook notation from day one:** every formula renders as LaTeX in standard STL notation, so a spec can be compared line by line with the formulas in papers and textbooks.
- **Convex or refused:** robustness is an ordinary Convex.jl expression, so Convex.jl's DCP rules refuse a non-convex problem; nothing is silently approximated.
- **Certificates from falsification:** for linear dynamics and affine predicates, falsifying a conjunctive requirement splits into one LP per atom and time. When an LP is infeasible, its dual multipliers prove the requirement cannot be broken there, so a failed falsification becomes a verification with a certificate. This is a core goal and reuses the same normal form.
- **Reuse, don't rebuild:** curvature comes from Convex.jl's own DCP analysis, and the min/max reformulation from its `minimum` and `maximum` atoms. Dynamics, costs and solvers stay entirely in the user's hands.
- **Features on demand:** nothing goes in until a real use case needs it (see Deferred features).

## The disciplined fragment

Robustness is nested min and max of predicate values, so its curvature follows Convex.jl's DCP rules, from syntax alone. Synthesis maximises robustness, so it needs it concave; falsification minimises it, so it needs it convex. Neither needs a separate mode: the user calls `maximize` or `minimize`, exactly as with any other expression.

| Construct | Robustness | Curvature |
| --- | --- | --- |
| Predicate μ(x) ≥ 0 | μ(x(t)) | μ's own: affine, concave or convex |
| Negation ¬φ | pushed down to predicates, turning μ into −μ | concave ↔ convex |
| `∧`, Always over a window | a min | concave when every part is concave or affine |
| `∨`, Eventually over a window | a max | convex when every part is convex or affine |
| Any operator over Between(t, t) | a time shift | unchanged |
| Implication φ → ψ | ¬φ ∨ ψ | as `∨` |
| Until φ U\[a,b\] ψ | a max over the switch time τ of (ψ at τ) ∧ (φ on \[0, τ\]) | convex only with a fixed switch time, Between(t, t) |

So a spec that only requires things (`∧`, Always, concave predicates) can be synthesised, and one that only offers alternatives (`∨`, Eventually, convex predicates) can be falsified. A choice under a requirement, as in G\[0,10\] F\[0,2\] μ, is neither: it needs a discrete choice, which later back ends handle (see Back-end roadmap).

Every STL formula has a **normal form**, the library's central abstraction. After negations are pushed down to predicates, five node types cover all of STL: `Atom` (a predicate over a window, possibly zero-width), `AllOf`, `AnyOf`, `AtSomeTime` (there is a τ in a window) and `AtAllTimes` (for every t in a window). Nested operators shift intervals, so G\[0,5\] G\[1,2\] μ becomes one atom, μ over \[1, 7\]. `AtAllTimes` only survives when its body contains a choice, as in G\[0,10\] F\[0,2\] μ.

**Time** has a single type, `Between(a, b)`: a window from a to b, relative to when the enclosing formula is evaluated. Temporal operators take it as their first argument, as in STL's G\[a,b\] φ. There is no separate point type: a single time t is written `Between(t, t)`, the standard STL idiom (F\[t,t\] or G\[t,t\]), and normalisation treats zero-width windows as plain shifts.

Every time is relative to a reference time. Temporal operators quantify over time like nested loops: G\[0,2\] F\[0,1\] μ is "for every τ₁ in \[0, 2\], for some τ₂ in \[τ₁, τ₁ + 1\], μ holds at τ₂". τ₀ is the outermost one, the time the spec is evaluated at (`robustness(spec; at = 0)`), and each `AtSomeTime` or `AtAllTimes` introduces a new one. Times under it are written relative to it, e.g. τ₁ + 1; in printouts variables are numbered τ₁, τ₂, … by depth, and times relative to τ₀ print as plain numbers.

## Pipeline

Two short passes, each a pure function.

1. **Normal form:** translate each operator into nodes, one rule per operator: `∧` becomes `AllOf`, `∨` and `→` become `AnyOf`, `Always` and `Eventually` over a window become `AtAllTimes` and `AtSomeTime`, and `Until` becomes a `AtSomeTime` over its switch time. `¬` negates the subtree it builds by De Morgan (AllOf ↔ AnyOf, AtAllTimes ↔ AtSomeTime, μ → −μ), so negations end up on predicates. `AtAllTimes` nodes are distributed and folded as they are built, so nested windows become single atoms. Robustness is unchanged. The result is an ordinary value, returned at any point by `normal_form(spec)`, and printed with each node's curvature.
2. **Robustness:** walk the tree, taking the min (`AllOf`, `AtAllTimes`, an atom over the times in its span) or max (`AnyOf`, `AtSomeTime`) of the children, with Julia's `minimum` and `maximum`, which Convex.jl extends to expressions through its `min` and `max` atoms. Binders range over the signals' sample times in their window.

The user then maximises or minimises `robustness(spec)`, or constrains it (≥ r guarantees satisfaction with margin r), alongside their own dynamics and costs, and solves with any conic solver Convex.jl supports.

## API sketch

The whole public surface is one time type, signals, `Holds` and three temporal operators, the connectives `∧ ∨ ¬ →`, `normal_form`, `robustness`, and a `latexify` recipe.

```julia
# What users write. Internal types (ReferenceTime, RelativeTime, Interval, Negated, the five node types) are defined in
# Implementation spec → Data structures.

Between(a, b)                          # a window from a to b after now; 0 ≤ a ≤ b
Signal(times, values; name = :x)       # piecewise linear, t ↦ ℝ or ℝᵖ; values a Convex.jl expression or numbers
Sampled(times, values; name = :x)      # discrete time: only the samples count

Holds(μ, signals...)                   # μ(states...) ≥ 0, with μ a plain Julia function
¬φ; φ ∧ ψ; φ ∨ ψ; φ → ψ                 # \neg, \wedge, \vee, \to; reduce(∧, φs) for a list
Always(Between(a, b), φ); Eventually(Between(a, b), φ); Until(Between(a, b), φ, ψ)

normal_form(spec)                      # the normalised tree, with each node's curvature
robustness(spec; at = 0)               # a Convex.jl expression (a number on recorded data)
latexify(spec)                         # with Latexify loaded
```

Using it alongside Convex.jl:

```julia
using DisciplinedSTL, Convex, Clarabel, LinearAlgebra

t = 0:0.5:10
P = Variable(2, 21)
U = Variable(2, 20)
pos = Signal(t, P; name = :pos)                       # piecewise linear, t ↦ ℝ²

stay_left(p) = 9 - p[1]
near_goal(p) = 1 - norm(p - [8, 8], Inf)

spec = Always(Between(0, 10), Holds(stay_left, pos)) ∧ Always(Between(6, 6), Holds(near_goal, pos))

ρ = robustness(spec)                                  # concave, so it can be maximised
dynamics = [P[:, k+1] == P[:, k] + 0.5 * U[:, k] for k in 1:20]
problem = maximize(ρ, [dynamics; P[:, 1] == [0, 0]; norm(vec(U), Inf) <= 2])
solve!(problem, Clarabel.Optimizer)

problem.optval   # the robustness of the solution; evaluate(ρ) reads the same value
```

`robustness(spec)` finds the signals through the formula, the way a Convex.jl problem finds its variables. Minimising a concave robustness, or maximising a convex one, is refused by Convex.jl like any other non-DCP problem.

Reading values back is plain Convex.jl: `solve!` returns the problem, `problem.optval` is the robustness at the optimum, and `evaluate(P)` the solved trajectory. On recorded data the signals hold numbers, so `robustness(spec)` is itself a number.

The normal form is visible from the first line of user code, with the curvature of each node's robustness, so it shows where convexity is lost:

```julia
julia> spec = Always(Between(0, 10), Holds(stay_left, pos)) ∧ Eventually(Between(2, 6), Holds(near_goal, pos));

julia> normal_form(spec)
AllOf                               NotDcp
├─ Atom stay_left(pos) on [0, 10]   Concave
└─ AtSomeTime τ₁ on [2, 6]            NotDcp
   └─ Atom near_goal(pos) at τ₁     Concave
```

Here the eventually is a max over times of a concave predicate, which is neither concave nor convex, so the spec can be neither maximised nor minimised as a single convex problem: reaching the goal at some time is a discrete choice.

Formulas also render as LaTeX in textbook notation, through a Latexify.jl recipe loaded as a package extension, so Latexify stays an optional dependency. Predicates print by function name, which is one more reason to write them as named functions:

```julia
julia> latexify(spec)
L"$\Box_{[0,10]}\,\mathrm{stay\_left}(pos) \wedge \Box_{[6,6]}\,\mathrm{near\_goal}(pos)$"

julia> latexify(Eventually(Between(2, 6), Holds(near_goal, pos)))
L"$\Diamond_{[2,6]}\,\mathrm{near\_goal}(pos)$"
```

Notation: `Always` renders as □ (`\Box`), `Eventually` as ◇ (`\Diamond`), `Until` as 𝒰 (`\mathcal{U}`), each with its window as a subscript, as in □\_\[0,10\] for Always(Between(0, 10), …). The formula renders as written, nesting and all, so it can be checked against a paper.

Because predicates are plain functions and formulas are plain values, users build their own vocabulary with ordinary Julia, e.g. `hold(region, T) = Always(Between(0, T), region)`, reuse one predicate across signals, e.g. `Holds(near_goal, car1)` and `Holds(near_goal, car2)`, and unit-test predicates on numbers, e.g. `stay_left([3, 4]) == 6`. There are no macros and no extension mechanism.

## Time representation

A signal is anything that answers two questions: its value at a time, `s(t)`, and which times in a window \[lo, hi\] decide a predicate of it there, `times(s, lo, hi)`. Robustness only asks these, so each representation brings its own semantics. Version 1 has two. **Piecewise-linear** signals (`Signal`, the default) give exact continuous-time guarantees for free; **sampled** signals (`Sampled`) give discrete-time STL, where only the samples count, as in stlpy.

The piecewise-linear argument: on each segment x(t) is affine in t, so a concave μ(x(t)) is concave in t, and a concave function on an interval attains its minimum at an endpoint. The min of μ over the sample times (and the window's ends) is therefore its min over every instant, so concave robustness is the exact continuous-time robustness of the interpolated signal, not a bound.

Two rules keep this exact:

- Window endpoints need not be sample times: they are added to the times checked and the signals are interpolated there, which keeps every piece between checked times affine.
- The guarantee covers the interpolated signal. Whether that matches the physical system depends on how the user writes the dynamics, which is outside the library.

Both are given by samples, values at sample times (a vector for a scalar signal, a p × K matrix otherwise), where the values are any Convex.jl expression (a variable, or an affine expression of inputs) or plain numbers for recorded data. Each signal has its own p and its own sample times. A predicate applied to several signals is checked at the union of their times; every piecewise-linear signal is affine on each piece of the merged grid, so exactness carries over. For a sampled signal, `times(s, lo, hi)` is its sample times in \[lo, hi\], and evaluating it elsewhere is an error.

Further representations fit the same interface. A piecewise-linear signal with jumps checks the values just before and after each jump. A Bézier (or B-spline) signal cannot be decided by finitely many times, but its curve over \[lo, hi\] lies in the convex hull of its control points there, so checking a concave predicate at those points gives a guaranteed lower bound; that needs the interface to return the values to check rather than times, with time-based signals deriving them from `times`. That generalisation waits for Bézier signals.

## Implementation spec for version 1

This section is the build contract: where earlier sketches in this document differ from it, this section wins.

### Scope

Version 1 builds the whole front end, robustness as a Convex.jl expression (so both synthesis and falsification of DCP specs), numeric evaluation and LaTeX output.

| In version 1 | Not in version 1 |
| --- | --- |
| `Between`; piecewise-linear `Signal` and discrete-time `Sampled`, with Convex.jl or numeric values | Bézier signals, signals with jumps |
| All STL operators, including `∨`, `→`, `Until` | Unbounded windows, past-time operators |
| `normal_form`, with negation normal form and folding | Grounding binders into finite `AnyOf`/`AllOf` |
| `robustness(spec)` as a Convex.jl expression, curvature per node | Certificates, MILP, GCS or DCCP back ends |
| `robustness` on recorded data (a number) | Rewrites beyond the fold and distribute rules below |
| `latexify` for formulas, via a package extension | LaTeX for normal forms |

### Decisions

| Question | Decision |
| --- | --- |
| Convex.jl or JuMP | Convex.jl, version 0.16 or later. Predicates return Convex.jl expressions or plain numbers. |
| Direction | Not a library concept: robustness is an expression, and the user maximises it (synthesis) or minimises it (falsification). Convex.jl's DCP check decides whether that is convex. |
| Interval semantics | Closed everywhere. φ U\[a,b\] ψ means: for some τ in \[a, b\], ψ holds at τ and φ holds on all of \[0, τ\], endpoints included. |
| Allowed windows | `Between(a, b)` requires 0 ≤ a ≤ b (bounded, future-time STL). This also guarantees every span the rules create is non-empty. |
| Evaluation time of the root | τ₀ = `at`, 0 by default. Every time a spec needs must lie inside each relevant signal's \[first(times), last(times)\], otherwise `ArgumentError`. |
| Window endpoints off the grid | Allowed. Endpoints are added to the times checked and signals are interpolated there; this keeps checks exact. |
| Signal names | `Signal(times, values; name = :x)`. Names are used only for printing and LaTeX. |
| Predicate names | `nameof(μ)`, so predicates should be named functions (a lambda prints with its generated name); a negated predicate prints as ¬name. |
| Julia version | 1.9 or later, for package extensions. |
| Connectives | Written only as operators `∧ ∨ ¬ →`; `And`, `Or`, `Not` and `Implies` are internal types. Chains nest as written, `a ∧ b ∧ c` being `(a ∧ b) ∧ c`, and both LaTeX and the normal form show the grouping. |
| Predicate requirements | Predicates must also accept plain numeric vectors and return a number (for robustness on recorded data), and should be written as generic, differentiable Julia code, e.g. using LinearAlgebra's norm, so a later DCCP back end can linearise them with ForwardDiff. Version 1 tests the first requirement; the second is documented. |
| Non-convex regions | Write obstacle avoidance as a `∨` of affine Holds (one half-space per face), not as one convex predicate such as outside(p) = norm(p − c, Inf) − r. Under a requirement held over time the `∨` form needs a discrete choice, which a MILP back end handles exactly; the single convex predicate cannot be maximised at all and only DCCP could use it. |

### Data structures

Times in the normal form are a reference time plus an offset (a `RelativeTime`). A `ReferenceTime` has a unique name (from `gensym`): `START` is τ₀, the time the spec is evaluated at, and each `Always`, `Eventually` or `Until` over a window creates a fresh one for the time it quantifies over, stored as the `ref_time` of its `AtSomeTime` or `AtAllTimes` node; that node's `window` is written in terms of times outside it, like a loop's range. Times under it are relative to its `ref_time`, so in G\[0,2\] F\[0,1\] μ the inner window is \[τ₁, τ₁ + 1\] with τ₁ the outer node's time, written before τ₁ has a value. Because reference times have unique names, no numbering is needed: sibling subtrees have different ones, and a pass that moves a subtree has nothing to renumber. Numbers (τ₁, τ₂, … by depth) are only assigned when printing.

```julia
# signals.jl
abstract type Signal end       # a representation implements s(t) and times(s, lo, hi)
struct PiecewiseLinear{E} <: Signal
    name::Symbol
    times::Vector{Float64}   # strictly increasing, length ≥ 2
    values::E                # a K-vector (scalar signal) or p × K matrix (signal in ℝᵖ), K = length(times):
end                          # numbers, or a Convex.jl expression such as Variable(K) or Variable(p, K)
struct Sampled{E} <: Signal; name::Symbol; times::Vector{Float64}; values::E; end
Signal(times, values; name::Symbol = :x)   # builds a PiecewiseLinear
(s::PiecewiseLinear)(t::Real)              # linear interpolation: a scalar or a p-vector
times(s::PiecewiseLinear, lo, hi)          # lo, hi and the sample times between
(s::Sampled)(t::Real)                      # the sample at t; ArgumentError if t is not a sample time
times(s::Sampled, lo, hi)                  # the sample times in [lo, hi]

# formulas.jl
struct Between                 # numbers kept as written, so they print as written (4, not 4.0)
    a::Real
    b::Real
    Between(a, b) = 0 <= a <= b ? new(a, b) : throw(ArgumentError("Between needs 0 ≤ a ≤ b, got [$a, $b]"))
end
abstract type Formula end
struct Holds <: Formula; μ::Function; signals::Vector{Signal}; end
Holds(μ::Function, signals::Signal...) = Holds(μ, collect(signals))
struct Not <: Formula; arg::Formula; end                  # internal: written ¬φ
struct And <: Formula; args::Vector{Formula}; end         # internal: written φ ∧ ψ
struct Or <: Formula; args::Vector{Formula}; end          # internal: written φ ∨ ψ
struct Implies <: Formula; lhs::Formula; rhs::Formula; end   # internal: written φ → ψ
struct Always <: Formula; when::Between; arg::Formula; end
struct Eventually <: Formula; when::Between; arg::Formula; end
struct Until <: Formula; when::Between; lhs::Formula; rhs::Formula; end
struct Negated <: Function; μ::Function; end              # the predicate −μ; Negated(Negated(μ)) is μ

# normal_form.jl
struct ReferenceTime; name::Symbol; end   # a time others are measured from
ReferenceTime() = ReferenceTime(gensym(:τ))   # a fresh, unique one
const START = ReferenceTime(:τ₀)    # τ₀: when the spec is evaluated
struct RelativeTime
    ref_time::ReferenceTime
    offset::Real
end
RelativeTime(ref_time::ReferenceTime) = RelativeTime(ref_time, 0)
Base.:+(t::RelativeTime, d::Real) = RelativeTime(t.ref_time, t.offset + d)
Base.:(==)(t::RelativeTime, u::RelativeTime)   # by value, so 1 == 1.0
struct Interval; lo::RelativeTime; hi::RelativeTime; end

abstract type Node end
struct Atom <: Node; holds::Holds; interval::Interval; end        # under a negation, holds.μ is Negated
struct AllOf <: Node; children::Vector{Node}; end
struct AnyOf <: Node; children::Vector{Node}; end
struct AtSomeTime <: Node; child::Node; window::Interval; ref_time::ReferenceTime; end    # child at some ref_time in window
struct AtAllTimes <: Node; child::Node; window::Interval; ref_time::ReferenceTime; end   # child at every ref_time in window
replace(x, ref_time => value)   # x with every time ref_time + c replaced by value + c (value a RelativeTime)

# curvature.jl
curvature(h::Holds)    # Convex.jl's vexity of μ: ConstVexity(), AffineVexity(), ConcaveVexity(), ConvexVexity() or NotDcp()
curvature(n::Node)     # the vexity of the node's robustness, by DCP rules for min and max

# robustness.jl
robustness(spec; at = 0)   # Convex.jl expression, or a number on recorded data; τ₀ = at
absolute(t::RelativeTime)  # the offset of a time relative to START; an error for any other
```

Exports: `Holds`, `Always`, `Eventually`, `Until`, `∧ ∨ ¬ →`, `Between`, `Signal`, `normal_form` and `robustness`; everything else, including `curvature`, is used qualified.

### Normalisation rules

`normal_form(spec)` is `_normal_form(spec, RelativeTime(START))`, and the internal `_normal_form(φ, now::RelativeTime)` translates φ evaluated at the time `now`; τ and σ below are fresh reference times, and "at τ" means at `RelativeTime(τ)`.

| Input | `_normal_form(φ, now)` |
| --- | --- |
| `Holds(μ, s…)` | `Atom(h, Interval(now, now))` |
| `¬φ` | `negate(nf(φ))` |
| `φ ∧ ψ` | `AllOf` of the parts |
| `φ ∨ ψ` | `AnyOf` of the parts |
| `φ → ψ` | `AnyOf(negate(nf(φ)), nf(ψ))` |
| `Always(I, φ)` | `quantify(t -> nf(φ, t), at_all_times, now + I)`: `AtAllTimes(nf(φ) at τ, now + I, τ)` |
| `Eventually(I, φ)` | `quantify(t -> nf(φ, t), AtSomeTime, now + I)`: `AtSomeTime(nf(φ) at τ, now + I, τ)` |
| `Until(I, φ, ψ)` | `AtSomeTime(AllOf(nf(ψ) at τ, AtAllTimes(nf(φ) at σ, Interval(now, τ), σ)), now + I, τ)`, both built with `quantify` |

Here nf is `_normal_form` and "nf(φ) at τ" means `_normal_form(φ, RelativeTime(τ))`. `now + I` is the window `Interval(now + a, now + b)`. `quantify(child_at, quantifier, window)` creates a fresh reference time τ, builds the child at it, `child_at(τ)`, and wraps it with `quantifier`, `AtSomeTime` or `at_all_times`, over the window; a window of a single time (a = b) is just a shift, `child_at(now + a)`, with no node. So `Until` over \[a, a\] has its switch at `now + a`, and its "φ up to the switch" over \[now, now\] is just φ at now.

`negate` works by De Morgan: `AllOf` ↔ `AnyOf`, `AtAllTimes` ↔ `AtSomeTime` (keeping window and ref_time), and each atom's μ becomes `Negated(μ)`. An atom over an interval means μ at all times in it, so its negation is `AtSomeTime(¬μ at τ, interval, τ)`, −μ at some time in it (just ¬μ when the interval is one time). So ¬(φ U ψ) becomes `AtAllTimes(AnyOf(¬ψ at τ, AtSomeTime(¬φ at σ, Interval(now, τ), σ)), W, τ)`, folded where it can be.

Every `AtAllTimes` is built by `at_all_times(child, W, τ)`, which applies two rules as it goes (so `_normal_form` and `negate` never leave one that could be folded):

1. **Distribute:** over `AllOf(cs)`, it becomes `AllOf(at_all_times(c, W, τ) for c in cs)`.
2. **Fold:** over `Atom(h, Interval(lo, hi))`, it becomes `Atom(h, Interval(lo′, hi′))`. The atom's interval swept across the window runs from its start at the window's start to its end at the window's end: lo′ = `replace(lo, τ => W.lo)`, hi′ = `replace(hi, τ => W.hi)`, so an endpoint relative to τ moves to that end of W and any other endpoint is unchanged. This is exact because spans are never empty (0 ≤ a ≤ b), so their union over the window is one interval.

Distribute and fold are what make concave robustness exact: every atom of a concave tree ends up with an explicit span, so the times checked include every sample time inside it. Flattening nested `AllOf`s or `AnyOf`s and merging overlapping atoms with the same predicate would change neither robustness nor curvature, so the normal form keeps the nesting as written, and merging is deferred (see Deferred features).

Binders that survive keep their reference times. `Base.show` prints the tree with one node per line (drawn by AbstractTrees.jl) and each node's curvature in a column: reference times as τ₁, τ₂, … by depth (numbered once per printout, so siblings reuse numbers as loops reuse `i`); a `RelativeTime` as its offset when relative to τ₀, otherwise as τₖ + offset; an interval as `at t` when lo = hi, otherwise `on [lo, hi]`.

### Curvature rules

A predicate's curvature comes from Convex.jl:

1. Build one placeholder `Convex.Variable(p)` per signal of the `Holds`, p being its dimension, and call μ on them. A negated μ is `Negated(μ)`, so this computes −μ and Convex.jl's analysis swaps concave and convex itself.
2. A plain number is `ConstVexity()`. A scalar Convex.jl expression has the curvature `Convex.vexity` gives it (`ConstVexity`, `AffineVexity`, `ConcaveVexity`, `ConvexVexity` or `NotDcp`). Anything else is an `ArgumentError` (predicates must return a scalar).

A node's curvature is that of its robustness, by the DCP rules for min and max:

| Node | Robustness | Curvature |
| --- | --- | --- |
| `Atom` at a point | μ(x(t)) | the predicate's |
| `Atom` over a window | min over the times in its span | concave if the predicate is constant, affine or concave, else not DCP |
| `AllOf`, `AtAllTimes` | min of the children | concave if every child is constant, affine or concave, else not DCP |
| `AnyOf`, `AtSomeTime` | max of the children | convex if every child is constant, affine or convex, else not DCP |

These are Convex.jl's own values and match what it reports for `robustness(spec)`, so the printed tree (which drops the `Vexity` suffix, e.g. `Concave`) explains Convex.jl's verdict node by node.

### Robustness and LaTeX

**`robustness(spec; at = 0)`**

Robustness is computed on the normal form by substitution, as STL's semantics are defined: `START` is first replaced by `at`, and each `AtSomeTime` or `AtAllTimes` replaces its `ref_time` by each value it tries, within its child (`replace(child, ref_time => t)`), so every time the walk meets is absolute. It uses Julia's `minimum` and `maximum`, which work on Convex.jl expressions through its `min` and `max` atoms and keep a single value as it is (so an atom at one time keeps its predicate's curvature):

| Node | Robustness |
| --- | --- |
| `Atom` over \[lo, hi\] | min over t in `times(signals, lo, hi)` of the predicate's value μ(s₁(t), …), for its signals |
| `AllOf` / `AnyOf` | min / max of the children |
| `AtSomeTime` over W | max over τ in `times(signals, W.lo, W.hi)`, for all the spec's signals, of the child with τ bound |
| `AtAllTimes` over W | min over the same set |

`times(signals, lo, hi)` is the sorted union of each signal's `times`. For piecewise-linear signals concave robustness is exact: between consecutive times checked every signal is affine in t, so a concave predicate is smallest at one of them. Otherwise quantified times are restricted to the signals' times: when minimising a max over a window (falsifying an eventually), this is exact for affine predicates (an affine function of t is largest at one of them) and a lower bound otherwise. Times outside a signal's range raise `ArgumentError`.

There is no separate `evaluate`: the library does not extend Convex.jl's. After a solve, `problem.optval` is the robustness of the solution, and `Convex.evaluate(robustness(spec))` reads it too, except where Convex.jl 0.16 fails on an expression that indexes a one-element value (a predicate such as `p[1]` on a 1 × K signal); written as a scalar signal, with predicates on the scalar, a one-dimensional signal avoids this.

**LaTeX**

The extension adds `Latexify.latexify(φ::Formula)`, returning a `LaTeXString` of the formula as written (normal forms are not rendered in version 1).

| Formula | LaTeX |
| --- | --- |
| `Holds(μ, s₁, s₂)` | `\mathrm{name}(s_1, s_2)`, with signal names and underscores escaped |
| `¬φ` | `\neg φ` |
| `φ ∧ ψ`, `φ ∨ ψ` | `φ_1 \wedge φ_2`, `φ_1 \vee φ_2` |
| `φ → ψ` | `φ \rightarrow ψ` |
| `Always(Between(a, b), φ)` | `\Box_{[a,b]}\, φ` |
| `Eventually(Between(a, b), φ)` | `\Diamond_{[a,b]}\, φ` |
| `Until(Between(a, b), φ, ψ)` | `φ \,\mathcal{U}_{[a,b]}\, ψ` |

An operand that is a conjunction, disjunction, implication or `Until` is wrapped in `\left( … \right)` whenever it sits under another operator. Numbers print as written, so `Between(0, 4)` prints as \[0,4\].

### Extension invariants and package layout

These keep later features (discrete-time and Bézier signals, certificates, MILP) purely additive:

1. **No grids in the tree.** Normal forms hold symbolic `RelativeTime`s and `Interval`s only; snapping to samples happens only when robustness is computed.
2. **Back ends arrive when needed.** Version 1 needs none: robustness is a Convex.jl expression. A back end for specs that need discrete choices (MILP and the rest of the roadmap) will be a second way to turn the normal form into a problem, without changing it.
3. **Grounding is separate.** Expanding binders onto a time grid, `ground(nf, grid)`, will be its own pass, never part of `normal_form`.
4. **Choice fixing is a named operation.** `fix_choices(nf, selection)` will return the tree with each `AnyOf` replaced by one chosen child and each `AtSomeTime` by its child at one chosen time. The name is reserved; it is implemented with the DCCP back end.
5. **Signal bounds are a planned field.** `Signal` will gain an optional `bounds` keyword (lower and upper bounds per component) for big-M constraints. Version 1 does not accept it, so no code should assume signals are unbounded or bounded.

```
DisciplinedSTL.jl/
  Project.toml                 # deps: Convex, AbstractTrees; weakdeps: Latexify; julia ≥ 1.9
  src/DisciplinedSTL.jl        # module, exports, includes
  src/signals.jl               # the Signal interface, PiecewiseLinear, Sampled
  src/formulas.jl              # Between, formula types, connectives, Negated
  src/normal_form.jl           # ReferenceTime, RelativeTime, Interval, nodes, normal_form, _normal_form, quantify, at_all_times, negate
  src/curvature.jl             # curvature of predicates and nodes
  src/robustness.jl            # robustness
  src/show.jl                  # printing of normal forms
  ext/DisciplinedSTLLatexifyExt.jl
  test/runtests.jl             # one test file per source file; test deps: Test, Clarabel, Latexify, LinearAlgebra
  docs/                        # Documenter.jl site: walkthrough and API reference
  examples/reach_and_hold.jl   # the API sketch example, runnable
```

### Back-end roadmap (after version 1)

Specs with a choice under a requirement, such as G\[0,10\] F\[0,2\] μ or obstacle avoidance held over time, have robustness that is neither concave nor convex. Specs whose choices all sit at the top, including BluSTL's tutorial spec ◇\[0,1\] □\[0,2\] |y − w| < 0.1, can be synthesised by solving one concave maximisation per branch and time and keeping the best. These back ends come next, in this order. Each reuses the normal form unchanged.

| Back end | Handles (synthesis) | How it uses the normal form | Needs |
| --- | --- | --- | --- |
| Enumeration | Choices only at the top, concave below | Solve one problem per branch of the top `AnyOf`/`AtSomeTime` (times among the sample times), keep the best | `ground` for the top binders |
| `MILP()` | Choices anywhere, affine atoms (mixed-integer convex with concave atoms) | Ground binders onto the sample times, then give each `AnyOf` binaries: ρ ≤ childᵢ + M(1 − zᵢ), Σzᵢ ≥ 1. Only max nodes need binaries. Stays in Convex.jl | `ground`, signal `bounds` for M, a mixed-integer solver |
| `DCCP()` | Anything, including non-concave atoms; local only | Iterate: at the current trajectory pick the best branch of every choice, `fix_choices`, linearise convex predicates, solve the concave problem, repeat | `fix_choices`, predicate gradients (ForwardDiff), its own solve loop |
| `GCS()` | Choices anywhere, affine atoms | Ground binders, turn time-ordered choices into a graph of convex regions, solve the GCS relaxation and round | `ground`, a graph-construction pass, a GCS relaxation in Julia (none exists yet); the largest piece of work |

### Worked examples and tests

All examples use one scalar signal and three affine predicates, so every value below can be checked by hand:

```julia
x = Signal(0:4, [0, 1, 3, 2, 0]; name = :x)   # a scalar signal: x(0..4) = 0, 1, 3, 2, 0
above1(x) = x - 1
above2(x) = x - 2
nonneg(x) = x
outside(x) = abs(x) - 1                         # convex, not concave
H(μ) = Holds(μ, x)
```

| # | Spec | Expected normal form | Robustness | Curvature |
| --- | --- | --- | --- | --- |
| 1 | `Always(Between(0, 4), H(above1))` | Atom above1(x) on \[0, 4\] | −1 | concave |
| 2 | `Eventually(Between(1, 3), H(above1))` | AtSomeTime τ₁ on \[1, 3\] → Atom above1(x) at τ₁ | 2 | convex |
| 3 | `Always(Between(0, 2), Always(Between(1, 2), H(above1)))` | Atom above1(x) on \[1, 4\] | −1 | concave |
| 4 | `Always(Between(0, 2), Eventually(Between(0, 1), H(above1)))` | AtAllTimes τ₁ on \[0, 2\] → AtSomeTime τ₂ on \[τ₁, τ₁ + 1\] → Atom above1(x) at τ₂ | 0 | neither |
| 5 | `¬Always(Between(0, 4), H(above1))` | AtSomeTime τ₁ on \[0, 4\] → Atom ¬above1(x) at τ₁ | 1 | convex |
| 6 | `Until(Between(1, 3), H(nonneg), H(above2))` | AtSomeTime τ₁ on \[1, 3\] → AllOf(Atom above2(x) at τ₁, Atom nonneg(x) on \[0, τ₁\]) | 0 | neither |
| 7 | `Always(Between(0, 1), H(above1)) ∧ Always(Between(1, 3), H(above1))` | AllOf(Atom above1(x) on \[0, 1\], Atom above1(x) on \[1, 3\]) | −1 | concave |
| 8 | `H(outside)` | Atom outside(x) at 0 | −1 | convex |
| 9 | `Always(Between(0.5, 2.5), H(above1))` | Atom above1(x) on \[0.5, 2.5\] | −0.5 | concave |

Concave robustness can be maximised (synthesis) and convex robustness minimised (falsification). Example 4 is the nesting regression test: an implementation that does not shift the inner window returns −1 instead of 0. Example 9 checks that off-grid endpoints are interpolated (x(0.5) = 0.5, x(2.5) = 2.5).

Required tests beyond the table:

- **Solving agrees with the table.** For the concave and convex examples, rebuild x with `X = Convex.Variable(5)`, add `X == [0, 1, 3, 2, 0]`, maximise (concave) or minimise (convex) `robustness(spec)` with Clarabel, and check that the optimum and `evaluate` of the expression match the table within 1e-6. Example 4's robustness is not DCP.
- **The design-doc example runs.** `examples/reach_and_hold.jl` solves, gives a positive optimum, and `evaluate(ρ)` matches it.
- **Errors.** `Between(2, 1)` and `Between(-1, 1)` throw `ArgumentError`; `Always(Between(0, 5), H(above1))` throws `ArgumentError` on robustness (outside x's range).
- **LaTeX.** `latexify(spec)` for example 1 is `L"$\Box_{[0,4]}\,\mathrm{above1}(x)$"`, and for example 6 it is `L"$\mathrm{nonneg}(x) \,\mathcal{U}_{[1,3]}\, \mathrm{above2}(x)$"`.
- **Printing.** `normal_form` output for examples 2, 4 and 6 matches the table's text, one node per line.

## Deferred features

Each of these is left out until the trigger in the right-hand column actually happens.

| Feature | Add it when |
| --- | --- |
| Enumeration, MILP, DCCP and GCS back ends (see Back-end roadmap), needed for choices under requirements, such as obstacle avoidance held over time | Planned next: typical specs have such choices |
| Bézier or B-spline signals | Smoothness matters more than exactness for a real use case |
| LaTeX output for normal forms | Users need to typeset normalised specs |
| A simplify function with a fixed set of valid rewrite rules (merging, pruning implied predicates, splitting small disjunctions into separate convex solves) | A natural formula is rejected that a simple rewrite would accept |
| Predicate weights or normalisation helpers | Units mixing causes visibly poor solutions |
| Built-in dynamics or MPC helpers | Never, unless boilerplate becomes painful; Convex.jl already does this |
| Parsing textual specs (Breach- or RTAMT-style strings) | Users need to import existing specs; no single text format is standard |

## Earlier open questions (resolved)

- **Convex.jl or JuMP?** Decided: Convex.jl (see Decisions). It gives predicate curvature checking for free; a later MILP or GCS back end can revisit this.
- **How is a predicate's curvature found?** Resolved: μ is a pure state function, and applying it to signals fixes each argument's dimension, so `curvature` calls μ on placeholder Convex.jl variables of those shapes and reads the vexity.
- **Separate synthesis and falsification modes?** Resolved: no. Robustness is a Convex.jl expression, so the direction is just `maximize` or `minimize`, as for any other expression, and Convex.jl's DCP check decides whether it is convex.
- **Interval semantics:** Decided: closed intervals throughout, including for `until` (see Decisions).
