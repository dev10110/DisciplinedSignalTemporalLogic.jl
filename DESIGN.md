# DisciplinedSTL.jl: Design

Nov 28, 2026 · @Dev

DisciplinedSTL.jl lets users write any STL specification as plain Julia values and get its robustness as a Convex.jl expression. Maximising it synthesises signals that satisfy the spec; minimising it falsifies the spec. As for any Convex.jl expression, its curvature decides which of the two is a convex problem, and the normal form shows, node by node, where that curvature comes from.

## Goals and principles

The library is a thin layer: it owns the STL syntax and the translation of robustness into min and max, and hands everything numerical, including the convexity check, to Convex.jl.

- **Any STL in:** every STL operator, including or, implication and until, can be written, stored and combined. Restrictions apply only when solving, never when writing.
- **Checked on demand:** any formula can show, at any time, the curvature of its robustness and of every subformula's, so it is clear whether it can be maximised, minimised, or neither, and which node decides that.
- **Textbook notation from day one:** every formula renders as LaTeX in standard STL notation, so a spec can be compared line by line with the formulas in papers and textbooks.
- **Convex or refused, unless asked:** robustness is an ordinary Convex.jl expression, so Convex.jl's DCP rules refuse a non-convex problem; nothing is silently approximated. A spec that needs discrete choices is solved only when the user gives a big-M constant, which turns them into binaries for a mixed-integer solver (see Choices).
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
| `At(t, φ)`, or any operator over a window t, t | a time shift | unchanged |
| Implication φ → ψ | ¬φ ∨ ψ | as `∨` |
| Until φ U\[a,b\] ψ | a max over the switch time τ of (ψ at τ) ∧ (φ on \[0, τ\]) | convex only with a fixed switch time, a window t, t |

So a spec that only requires things (`∧`, Always, concave predicates) can be synthesised, and one that only offers alternatives (`∨`, Eventually, convex predicates) can be falsified. A choice under a requirement, as in G\[0,10\] F\[0,2\] μ, is neither: it needs a discrete choice, which a mixed-integer solver makes (see Choices).

Every STL formula has a **normal form**, the library's central abstraction. After negations are pushed down to predicates, five node types cover all of STL: `Atom` (a predicate over a window, possibly zero-width), `AllOf`, `AnyOf`, `AtSomeTime` (there is a τ in a window) and `AtAllTimes` (for every t in a window). Nested operators shift intervals, so G\[0,5\] G\[1,2\] μ becomes one atom, μ over \[1, 7\]. `AtAllTimes` only survives when its body contains a choice, as in G\[0,10\] F\[0,2\] μ.

**Time** is plain numbers: temporal operators take their window as their first two arguments, `Always(a, b, φ)` for STL's G\[a,b\] φ, a window from a to b relative to when the enclosing formula is evaluated. Internally a window is a `Between(a, b)`. A single time t is `At(t, φ)`, which is `Always(t, t, φ)`, the standard STL idiom (G\[t,t\]), and normalisation treats zero-width windows as plain shifts.

Every time is relative to "now". Temporal operators quantify over time like nested loops: G\[0,2\] F\[0,1\] μ is "for every τ₁ in \[0, 2\], for some τ₂ in \[τ₁, τ₁ + 1\], μ holds at τ₂". At the top, now is the time the spec is evaluated at (`robustness(spec; at = 0)`); under an operator, now is the time that operator is trying. So the normal form stores windows exactly as users write them, and the τ names only appear when printing: times under the k-th enclosing operator print as τₖ + c, and top-level times as plain numbers.

## Pipeline

Two short passes, each a pure function.

1. **Normal form:** translate each operator into nodes, one rule per operator: `∧` becomes `AllOf`, `∨` and `→` become `AnyOf`, `Always` and `Eventually` over a window become `AtAllTimes` and `AtSomeTime`, and `Until` over a window becomes an `UntilNode`. `¬` negates the subtree it builds by De Morgan (AllOf ↔ AnyOf, AtAllTimes ↔ AtSomeTime, UntilNode ↔ ReleaseNode, μ → −μ), so negations end up on predicates. `AtAllTimes` nodes are distributed and folded as they are built, so nested windows become single atoms. Robustness is unchanged. The result is an ordinary value, returned at any point by `normal_form(spec)`, and printed with each node's curvature.
2. **Robustness:** walk the tree with a numeric now, taking the min (`AllOf`, `AtAllTimes`, an atom over the times in its interval) or max (`AnyOf`, `AtSomeTime`) of the children, with Julia's `minimum` and `maximum`, which Convex.jl extends to expressions through its `min` and `max` atoms. An operator tries the signals' times in its window and evaluates its child with now at each.

The user then maximises or minimises `robustness(spec)`, or constrains it (≥ r guarantees satisfaction with margin r), alongside their own dynamics and costs, and solves with any conic solver Convex.jl supports.

## API sketch

The whole public surface is signals, predicates applied to them with a dot, four temporal operators, the connectives `∧ ∨ ¬ →`, `normal_form`, `robustness` (with a big-M keyword for specs with choices), `ConvexConcave` for solving those locally, and a `latexify` recipe.

```julia
# What users write. Internal types (Negated, the normal-form node types) are defined in
# Implementation spec → Data structures.

Signal(times, values; name = :x)       # piecewise linear, t ↦ ℝ or ℝᵖ; values a Convex.jl expression or numbers
Signal(times; dims = 1, name = :x)     # the same, with values a new variable: a signal to design
Sampled(times, values; name = :x)      # discrete time: only the samples count (also Sampled(times; dims))

μ.(args...)                            # μ(args...) ≥ 0, μ a plain Julia function; signals among args at each time
¬φ; φ ∧ ψ; φ ∨ ψ; φ → ψ                 # \neg, \wedge, \vee, \to; ∧(φs...) for a list
Always(a, b, φ); Eventually(a, b, φ); Until(a, b, φ, ψ)   # windows from a to b after now; 0 ≤ a ≤ b
At(t, φ)                               # Always(t, t, φ)

normal_form(spec)                      # the normalised tree, with each node's curvature
robustness(spec; at = 0)               # a Convex.jl expression (a number on recorded data)
robustness(spec; M = 1000)             # its choices made with binaries, for a mixed-integer solver
solve!(problem, ConvexConcave(optimizer; iterations = 50))   # or locally, with a convex solver
latexify(spec)                         # with Latexify loaded
```

Using it alongside Convex.jl:

```julia
using DisciplinedSTL, Convex, Clarabel, LinearAlgebra

pos = Signal(0:0.5:10; dims = 2, name = :pos)         # piecewise linear, t ↦ ℝ², to design
acc = Sampled(0:0.5:9.5; dims = 2, name = :acc)   # held over each step

stay_left(p) = 9 - p[1]
near_goal(p) = 1 - norm(p - [8, 8], Inf)

spec = Always(0, 10, stay_left.(pos)) ∧ At(6, near_goal.(pos))

ρ = robustness(spec)                                  # concave, so it can be maximised
P, U = pos.values, acc.values   # their samples, one per column
dynamics = [P[:, k+1] == P[:, k] + 0.5 * U[:, k] for k in 1:20]
problem = maximize(ρ, [dynamics; pos(0) == [0, 0]; norm(vec(U), Inf) <= 2])
solve!(problem, Clarabel.Optimizer)

problem.optval   # the robustness of the solution; evaluate(ρ) reads the same value
```

`robustness(spec)` finds the signals through the formula, the way a Convex.jl problem finds its variables. Minimising a concave robustness, or maximising a convex one, is refused by Convex.jl like any other non-DCP problem.

Reading values back is plain Convex.jl: `solve!` returns the problem, `problem.optval` is the robustness at the optimum, and `evaluate(P)` the solved trajectory. On recorded data the signals hold numbers, so `robustness(spec)` is itself a number.

The normal form is visible from the first line of user code, with the curvature of each node's robustness, so it shows where convexity is lost:

```julia
julia> spec = Always(0, 10, stay_left.(pos)) ∧ Eventually(2, 6, near_goal.(pos));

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

julia> latexify(Eventually(2, 6, near_goal.(pos)))
L"$\Diamond_{[2,6]}\,\mathrm{near\_goal}(pos)$"
```

Notation: `Always` renders as □ (`\Box`), `Eventually` as ◇ (`\Diamond`), `Until` as 𝒰 (`\mathcal{U}`), each with its window as a subscript, as in □\_\[0,10\] for Always(0, 10, …); `At(6, φ)` renders as □\_\[6,6\]. The formula renders as written, nesting and all, so it can be checked against a paper.

Because predicates are plain functions and formulas are plain values, users build their own vocabulary with ordinary Julia, e.g. `hold(region, T) = Always(0, T, region)` or `inside(pos, rect)` as a `∧` of its faces, reuse one predicate across signals and parameters, e.g. `near.(car1, goal)` and `near.(car2, home)`, and unit-test predicates on numbers, e.g. `stay_left([3, 4]) == 6`. There are no macros and no extension mechanism.

**Predicates apply to signals by broadcasting.** `μ.(args...)` with a signal among the arguments is Julia's broadcasting, over the times of the signal, and the library's broadcast style turns it into the formula μ(args...) ≥ 0, with each signal standing for its value at the time checked and the other arguments passed as they are. So one definition of μ, on values, serves both as the predicate (unit-testable on numbers) and, dotted, as the formula, and its name comes from `nameof(μ)` with no repetition. Parameters are arguments rather than closures, so the normal form prints an atom as its call, `right_of(pos, 7)`. Without the dot, μ runs on the signal itself and fails inside μ; an error hint then says to write `μ.(signal)`. Only a single dotted call is a predicate: fused arithmetic such as `9 .- first.(pos)` is not supported.

## Time representation

A signal (an `AbstractSignal`) is anything that answers two questions: its value at a time, `s(t)`, and which times in a window \[lo, hi\] decide a predicate of it there, `times(s, lo, hi)`. Robustness only asks these, so each representation brings its own semantics. Version 1 has two. **Piecewise-linear** signals (`Signal`, the default) give exact continuous-time guarantees for free; **sampled** signals (`Sampled`) give discrete-time STL, where only the samples count, as in stlpy.

The piecewise-linear argument: on each segment x(t) is affine in t, so a concave μ(x(t)) is concave in t, and a concave function on an interval attains its minimum at an endpoint. The min of μ over the sample times (and the window's ends) is therefore its min over every instant, so concave robustness is the exact continuous-time robustness of the interpolated signal, not a bound.

Two rules keep this exact:

- Window endpoints need not be sample times: they are added to the times checked and the signals are interpolated there, which keeps every piece between checked times affine.
- The guarantee covers the interpolated signal. Whether that matches the physical system depends on how the user writes the dynamics, which is outside the library.

Both are given by samples, values at sample times (a vector for a scalar signal, a p × K matrix otherwise), where the values are any Convex.jl expression (a variable, or an affine expression of inputs) or plain numbers for recorded data. Each signal has its own p and its own sample times. A predicate applied to several signals is checked at the union of their times; every piecewise-linear signal is affine on each piece of the merged grid, so exactness carries over. For a sampled signal, `times(s, lo, hi)` is its sample times in \[lo, hi\], and evaluating it elsewhere is an error.

Further representations fit the same interface. A piecewise-linear signal with jumps checks the values just before and after each jump. A Bézier (or B-spline) signal cannot be decided by finitely many times, but its curve over \[lo, hi\] lies in the convex hull of its control points there, so checking a concave predicate at those points gives a guaranteed lower bound; that needs the interface to return the values to check rather than times, with time-based signals deriving them from `times`. That generalisation waits for Bézier signals.

## Implementation spec for version 1

This section is the build contract: where earlier sketches in this document differ from it, this section wins.

### Scope

Version 1 builds the whole front end, robustness as a Convex.jl expression (so both synthesis and falsification of DCP specs), big-M choices for specs that need them, numeric evaluation and LaTeX output.

| In version 1 | Not in version 1 |
| --- | --- |
| `Between`; piecewise-linear `Signal` and discrete-time `Sampled`, with Convex.jl or numeric values | Bézier signals, signals with jumps |
| All STL operators, including `∨`, `→`, `Until` | Unbounded windows, past-time operators |
| `normal_form`, with negation normal form and folding | Merging or pruning rewrites |
| `robustness(spec)` as a Convex.jl expression, curvature per node | Certificates, GCS, and DCCP's linearised convex predicates |
| Big-M choices, solved by any mixed-integer solver or locally by `ConvexConcave` | Warm starts for `ConvexConcave` |
| `robustness` on recorded data (a number) | Rewrites beyond the fold and distribute rules below |
| `latexify` for formulas, via a package extension | LaTeX for normal forms |

### Decisions

| Question | Decision |
| --- | --- |
| Convex.jl or JuMP | Convex.jl, version 0.16 or later. Predicates return Convex.jl expressions or plain numbers. |
| Direction | Not a library concept: robustness is an expression, and the user maximises it (synthesis) or minimises it (falsification). Convex.jl's DCP check decides whether that is convex. |
| Interval semantics | Closed everywhere. φ U\[a,b\] ψ means: for some τ in \[a, b\], ψ holds at τ and φ holds on all of \[0, τ\], endpoints included. |
| Allowed windows | A window a, b requires 0 ≤ a ≤ b (bounded, future-time STL). This also guarantees every span the rules create is non-empty. |
| Evaluation time of the root | τ₀ = `at`, 0 by default. Every time a spec needs must lie inside each relevant signal's \[first(times), last(times)\], otherwise `ArgumentError`. |
| Window endpoints off the grid | Allowed. Endpoints are added to the times checked and signals are interpolated there; this keeps checks exact. |
| Signal names | `Signal(times, values; name = :x)`. Names are used only for printing and LaTeX. |
| Predicate names | `nameof(μ)`, printed with the arguments as a call: signals by name, other arguments as they are, e.g. `right_of(pos, 7)`. A negated predicate prints as ¬right_of(pos, 7). Predicates should be named functions; a closure prints as an anonymous function. |
| Julia version | 1.9 or later, for package extensions. |
| Connectives | Written only as operators `∧ ∨ ¬ →`; `And`, `Or`, `Not` and `Implies` are internal types. Chains nest as written, `a ∧ b ∧ c` being `(a ∧ b) ∧ c`, and both LaTeX and the normal form show the grouping; `∧(a, b, c)` (or `∧(φs...)`) is one conjunction of three. |
| Predicate requirements | Predicates must also accept plain numeric vectors and return a number (for robustness on recorded data), and should be written as generic, differentiable Julia code, e.g. using LinearAlgebra's norm, so a later DCCP method can linearise them with ForwardDiff. Version 1 tests the first requirement; the second is documented. |
| Non-convex regions | Write obstacle avoidance as a `∨` of affine predicates (one half-space per face), or `¬inside(obstacle)` with inside a `∧` of faces, not as one convex predicate such as outside(p) = norm(p − c, Inf) − r. Under a requirement held over time the `∨` form needs a discrete choice, which a mixed-integer solver makes exactly; the single convex predicate cannot be maximised at all and only DCCP could use it. |

### Data structures

Times in the normal form are numbers relative to now, the time the nearest enclosing `AtSomeTime`, `AtAllTimes`, `UntilNode` or `ReleaseNode` is trying, or the evaluation time at the top. Windows and intervals are `Between`s. This is how relative time survives inside operators: in G\[0,2\] F\[0,1\] μ the inner window is `Between(0, 1)`, meaning \[τ₁, τ₁ + 1\] for whichever τ₁ the outer operator tries. The one stretch of time that needs two references, from the start of an `Until`'s window to its switch time, is held by `UntilNode` itself.

```julia
# signals.jl
abstract type AbstractSignal end   # a signal type implements s(t) and times(s, lo, hi)
struct Signal{E} <: AbstractSignal   # piecewise linear
    name::Symbol
    times::Vector{Float64}   # strictly increasing, length ≥ 2
    values::E                # a K-vector (scalar signal) or p × K matrix (signal in ℝᵖ), K = length(times):
end                          # numbers, or a Convex.jl expression such as Variable(K) or Variable(p, K)
struct Sampled{E} <: AbstractSignal; name::Symbol; times::Vector{Float64}; values::E; end
Signal(times, values; name::Symbol = :x)
Signal(times; dims = 1, name)              # values: a new Variable(K), or Variable(dims, K)
(s::Signal)(t::Real)                       # linear interpolation: a scalar or a p-vector
times(s::Signal, lo, hi)                   # lo, hi and the sample times between
(s::Sampled)(t::Real)                      # the sample at t; ArgumentError if t is not a sample time
times(s::Sampled, lo, hi)                  # the sample times in [lo, hi]

# formulas.jl
struct Between                 # numbers kept as written, so they print as written (4, not 4.0)
    a::Real
    b::Real
    Between(a, b) = 0 <= a <= b ? new(a, b) : throw(ArgumentError("a window needs 0 ≤ a ≤ b, got [$a, $b]"))
end
abstract type Formula end
struct Holds <: Formula; μ::Function; args::Tuple; signals::Vector{AbstractSignal}; end   # built by μ.(args...)
apply(h::Holds, value)    # μ(args...), each signal s among args replaced by value(s)
struct Predicate <: Broadcast.BroadcastStyle end   # the broadcast style of signals: μ.(args...) builds a Holds
struct Not <: Formula; arg::Formula; end                  # internal: written ¬φ
struct And <: Formula; args::Vector{Formula}; end         # internal: written φ ∧ ψ
struct Or <: Formula; args::Vector{Formula}; end          # internal: written φ ∨ ψ
struct Implies <: Formula; lhs::Formula; rhs::Formula; end   # internal: written φ → ψ
struct Always <: Formula; when::Between; arg::Formula; end
struct Eventually <: Formula; when::Between; arg::Formula; end
struct Until <: Formula; when::Between; lhs::Formula; rhs::Formula; end
Always(a, b, φ); Eventually(a, b, φ); Until(a, b, φ, ψ)   # build the Between
At(t, φ) = Always(t, t, φ)
struct Negated <: Function; μ::Function; end              # the predicate −μ; Negated(Negated(μ)) is μ

# normal_form.jl
abstract type Node end
struct Atom <: Node; holds::Holds; interval::Between; end    # under a negation, holds.μ is Negated
struct AllOf <: Node; children::Vector{Node}; end
struct AnyOf <: Node; children::Vector{Node}; end
struct AtSomeTime <: Node; child::Node; window::Between; end   # child at some time in window
struct AtAllTimes <: Node; child::Node; window::Between; end   # child at every time in window
struct UntilNode <: Node; lhs::Node; rhs::Node; window::Between; end   # rhs at some s in window, lhs from the window start to s
struct ReleaseNode <: Node; lhs::Node; rhs::Node; window::Between; end # its negation
normal_form(spec) = _normal_form(spec, 0)
_normal_form(φ, offset::Real)   # the tree of φ at offset after now
at_all_times(child, window)     # AtAllTimes, folded or distributed where it can be

# curvature.jl
curvature(h::Holds)    # Convex.jl's vexity of μ: ConstVexity(), AffineVexity(), ConcaveVexity(), ConvexVexity() or NotDcp()
curvature(n::Node)     # the vexity of the node's robustness, by DCP rules for min and max

# choice.jl
mutable struct Choice <: Convex.AbstractExpr   # the best of its options; a Convex.jl atom
    children::Vector{Convex.AbstractExpr}       # the options
    size::Tuple{Int,Int}                        # (1, 1)
    weights::Convex.Variable                    # which option is chosen: binary, or relaxed by ConvexConcave
    M::Union{Nothing,Float64}                   # nothing: Convex.jl's max; a number: big-M choice
end
best_of(values)            # a number on recorded data, else a Choice

# robustness.jl
robustness(spec; at = 0, M = nothing)   # Convex.jl expression, or a number on recorded data
robustness(n, now, signals)    # the node's robustness with now at the number `now`

# convex_concave.jl
struct ConvexConcave; optimizer; iterations::Int; end
Convex.solve!(problem, ::ConvexConcave)   # relax the choices, then fix them in turn and re-solve
```

Exports: `AbstractSignal`, `Signal`, `Sampled`, `Always`, `At`, `Eventually`, `Until`, `∧ ∨ ¬ →`, `normal_form`, `robustness` and `ConvexConcave`; everything else, including `Holds`, `Between`, `curvature` and `Choice`, is used qualified.

### Normalisation rules

`normal_form(spec)` is `_normal_form(spec, 0)`, and the internal `_normal_form(φ, offset)` translates φ evaluated at `offset` after now. The offset only grows through windows of a single time (a = b), which are just shifts; every other operator builds its operand at offset 0, relative to the time it tries. With `I = Between(a, b)` and `o + I = Between(o + a, o + b)`:

| Input | `_normal_form(φ, o)` |
| --- | --- |
| `μ.(args…)`, a `Holds` | `Atom(h, Between(o, o))` |
| `¬φ` | `negate(_normal_form(φ, o))` |
| `φ ∧ ψ`, `φ ∨ ψ` | `AllOf`, `AnyOf` of the parts |
| `φ → ψ` | `AnyOf(negate(_normal_form(φ, o)), _normal_form(ψ, o))` |
| `Always(I, φ)` | `at_all_times(_normal_form(φ, 0), o + I)`; for a = b, `_normal_form(φ, o + a)` |
| `Eventually(I, φ)` | `AtSomeTime(_normal_form(φ, 0), o + I)`; for a = b, `_normal_form(φ, o + a)` |
| `Until(I, φ, ψ)` | `AllOf(_normal_form(G[0,a] φ, o), UntilNode(_normal_form(φ, 0), _normal_form(ψ, 0), o + I))`: φ from now to the window's start is an ordinary always (omitted when a = 0), and the `UntilNode` is ψ at some s in the window with φ from the window's start to s; for a = b, the normal form of `G[0,a] φ ∧ F[a,a] ψ` |

`negate` works by De Morgan: `AllOf` ↔ `AnyOf`, `AtAllTimes` ↔ `AtSomeTime`, `UntilNode` ↔ `ReleaseNode`, and each atom's μ becomes `Negated(μ)`. An atom over an interval means μ at all times in it, so its negation is `AtSomeTime(Atom(¬μ, Between(0, 0)), interval)`, −μ at some time in it (just ¬μ when the interval is one time). Negating an `AtSomeTime` goes through `at_all_times`, so the result is folded where it can be.

Every `AtAllTimes` is built by `at_all_times(child, W)`, which applies two rules as it goes (so no `AtAllTimes` that could be folded is ever left):

1. **Distribute:** over `AllOf(cs)`, it becomes `AllOf(at_all_times(c, W) for c in cs)`.
2. **Fold:** over `Atom(h, \[c, d\])`, it becomes `Atom(h, \[W.a + c, W.b + d\])`: the atom's interval swept across the window, window addition. This is exact because intervals are never empty (0 ≤ a ≤ b), so their union over the window is one interval.

Distribute and fold are what make concave robustness exact: every atom of a concave tree ends up with an explicit interval, so the times checked include every sample time inside it. Flattening nested `AllOf`s or `AnyOf`s and merging overlapping atoms with the same predicate would change neither robustness nor curvature, so the normal form keeps the nesting as written, and merging is deferred (see Deferred features).

`Base.show` prints the tree with one node per line (drawn by AbstractTrees.jl) and each node's curvature in a column. Each node is printed with its depth, the number of operators around it: the k-th operator's time prints as τₖ, so a time c under depth k prints as τₖ + c and under depth 0 as c; an interval prints as `at t` when its ends are equal, otherwise `on [lo, hi]`. An `UntilNode` at depth k names its switch time τₖ₊₁ (for its `rhs`) and the times from the window's start up to it τₖ₊₂ (for its `lhs`).

### Curvature rules

A predicate's curvature comes from Convex.jl:

1. Build one placeholder `Convex.Variable(p)` per signal of the `Holds`, p being its dimension, and call μ on the arguments with the placeholders in place of the signals. A negated μ is `Negated(μ)`, so this computes −μ and Convex.jl's analysis swaps concave and convex itself.
2. A plain number is `ConstVexity()`. A scalar Convex.jl expression has the curvature `Convex.vexity` gives it (`ConstVexity`, `AffineVexity`, `ConcaveVexity`, `ConvexVexity` or `NotDcp`). Anything else is an `ArgumentError` (predicates must return a scalar).

A node's curvature is that of its robustness, by the DCP rules for min and max:

| Node | Robustness | Curvature |
| --- | --- | --- |
| `Atom` at a point | μ(x(t)) | the predicate's |
| `Atom` over a window | min over the times in its span | concave if the predicate is constant, affine or concave, else not DCP |
| `AllOf`, `AtAllTimes` | min of the children | concave if every child is constant, affine or concave, else not DCP |
| `AnyOf`, `AtSomeTime` | max of the children | convex if every child is constant, affine or convex, else not DCP |
| `UntilNode`, `ReleaseNode` | a max of mins, a min of maxes | not DCP |

These are Convex.jl's own values and match what it reports for `robustness(spec)`, so the printed tree (which drops the `Vexity` suffix, e.g. `Concave`) explains Convex.jl's verdict node by node.

### Robustness and LaTeX

**`robustness(spec; at = 0)`**

Robustness is computed on the normal form by a walk with a numeric now, as STL's semantics are defined: `robustness(n, now, signals)` starts at `now = at`, and each `AtSomeTime`, `AtAllTimes`, `UntilNode` or `ReleaseNode` evaluates its child with now at each time it tries. Mins use Julia's `minimum`, which works on Convex.jl expressions through its `min` atom; maxes use `best_of`, which builds a `Choice` (a number on recorded data). Both keep a single value as it is, so an atom at one time keeps its predicate's curvature:

| Node | Robustness |
| --- | --- |
| `Atom` over \[c, d\] | min over t in `times(signals, now + c, now + d)` of the predicate's value μ(s₁(t), …), for its signals |
| `AllOf` / `AnyOf` | min / best of the children |
| `AtSomeTime` over W | best over τ in `times(signals, now + W.a, now + W.b)`, for all the spec's signals, of the child with now = τ |
| `AtAllTimes` over W | min over the same set |
| `UntilNode` | best over switch times s in that set of min(rhs at s, the running min of lhs over the set's times up to s) |
| `ReleaseNode` | min over s of best(rhs at s, the running best of lhs up to s) |

The running min makes an Until linear in the number of times: lhs is evaluated once per time, not once per pair of times.

`times(signals, lo, hi)` is the sorted union of each signal's `times`. For piecewise-linear signals concave robustness is exact: between consecutive times checked every signal is affine in t, so a concave predicate is smallest at one of them. Otherwise quantified times are restricted to the signals' times: when minimising a max over a window (falsifying an eventually), this is exact for affine predicates (an affine function of t is largest at one of them) and a lower bound otherwise. Times outside a signal's range raise `ArgumentError`.

There is no separate `evaluate`: the library does not extend Convex.jl's. After a solve, `problem.optval` is the robustness of the solution, and `Convex.evaluate(robustness(spec))` reads it too, except where Convex.jl 0.16 fails on an expression that indexes a one-element value (a predicate such as `p[1]` on a 1 × K signal); written as a scalar signal, with predicates on the scalar, a one-dimensional signal avoids this.

**LaTeX**

The extension adds `Latexify.latexify(φ::Formula)`, returning a `LaTeXString` of the formula as written (normal forms are not rendered in version 1).

| Formula | LaTeX |
| --- | --- |
| `μ.(s₁, c)` | `\mathrm{name}(s_1, c)`, with signals by name, other arguments as printed, and underscores escaped |
| `¬φ` | `\neg φ` |
| `φ ∧ ψ`, `φ ∨ ψ` | `φ_1 \wedge φ_2`, `φ_1 \vee φ_2` |
| `φ → ψ` | `φ \rightarrow ψ` |
| `Always(a, b, φ)`, and `At(t, φ)` as a, b = t, t | `\Box_{[a,b]}\, φ` |
| `Eventually(a, b, φ)` | `\Diamond_{[a,b]}\, φ` |
| `Until(a, b, φ, ψ)` | `φ \,\mathcal{U}_{[a,b]}\, ψ` |

An operand that is a conjunction, disjunction, implication or `Until` is wrapped in `\left( … \right)` whenever it sits under another operator. Numbers print as written, so a window 0, 4 prints as \[0,4\].

### Extension invariants and package layout

These keep later features (Bézier signals, certificates, other ways to make choices) purely additive:

1. **No grids in the tree.** Normal forms hold relative `Between` windows only; snapping to samples happens only when robustness is computed.
2. **Choices live in the expression.** Every max of robustness is a `Choice` atom inside the Convex.jl expression, so a later method for making choices needs only the expression or the problem, not the normal form.
3. **Signal bounds are a planned field.** `Signal` may gain an optional `bounds` keyword (lower and upper bounds per component) to derive tight big-M constants instead of the user's `M`. No code should assume signals are unbounded or bounded.

```
DisciplinedSTL.jl/
  Project.toml                 # deps: Convex, AbstractTrees; weakdeps: Latexify; julia ≥ 1.9
  src/DisciplinedSTL.jl        # module, exports, includes
  src/signals.jl               # AbstractSignal and its two types, Signal and Sampled
  src/formulas.jl              # Between (and shifting it), formula types and their broadcasting, connectives, Negated
  src/normal_form.jl           # nodes, normal_form, _normal_form, at_all_times, negate
  src/curvature.jl             # curvature of predicates and nodes
  src/choice.jl                # the Choice atom and best_of
  src/robustness.jl            # robustness
  src/convex_concave.jl        # ConvexConcave, the local method for choices
  src/show.jl                  # printing of normal forms
  ext/DisciplinedSTLLatexifyExt.jl
  test/runtests.jl             # one test file per source file; test deps: Test, Clarabel, HiGHS, Latexify, LinearAlgebra
  docs/                        # Documenter.jl site: walkthrough and API reference
  examples/reach_and_hold.jl   # the API sketch example, runnable
  examples/stlpy.jl            # stlpy-style benchmarks, solved with HiGHS
```

### Choices

Specs with a choice under a requirement, such as G\[0,10\] F\[0,2\] μ or obstacle avoidance held over time, have robustness that is neither concave nor convex. Every max in robustness (an `AnyOf`, an `AtSomeTime`, the switch time of an `UntilNode`, the inner best of a `ReleaseNode`) is built by `best_of` as a `Choice`, a Convex.jl atom over its options. By default it is Convex.jl's max (convex: t ≥ every option), so convex specs behave exactly as before. `robustness(spec; M)` sets a big-M constant on every choice in the expression, which turns each into a choice of one option with binary weights, t ≤ option i + M(1 − zᵢ) with ∑zᵢ = 1: concave in the options, so DCP-valid only where robustness is maximised, and Convex.jl's own check refuses it anywhere else (minimising it, or a constraint ρ ≤ r). `evaluate(ρ)` stays the true max.

Two ways to make the choices, both by the optimizer passed to `solve!`:

| `solve!(problem, …)` | How | Finds | Scales |
| --- | --- | --- | --- |
| a mixed-integer optimizer | branch and bound on the binary weights: HiGHS for affine predicates, Pajarito (outer approximation with HiGHS and Clarabel) or a commercial solver for conic ones | the best | exponentially in the number of choices, at worst |
| `ConvexConcave(optimizer)` | relax the weights to \[0, 1\] and solve; then repeatedly fix each choice to its best option at the current solution and solve that concave problem, until the robustness stops improving | a local best, never worse than its start | one convex solve per step |

`ConvexConcave` is the base for DCCP, which adds linearising convex predicates to the same loop, so it is kept for larger problems even though mixed-integer solves today's benchmarks. To falsify a spec, maximise the robustness of its negation, whose choices are the original's requirements.

Tried and dropped:

- **A hand-written branch and bound** over the relaxation: with big-M weights the relaxation bounds nothing until nearly every choice is made, so it enumerated, and mixed-integer solvers already do the same search with presolve and cuts.
- **A `MixedInteger(optimizer)` type**, which set M on the problem's choices for one solve and reset them: the keyword does the same, and the optimizer is passed as it is.
- **Indicator constraints and DisjunctiveProgramming.jl** in place of big-M: indicators need no M, but HiGHS lacks them and MathOptInterface's bridge to big-M needs variable bounds, and DisjunctiveProgramming.jl (big-M, hull and indicator reformulations of disjunctions) is built on JuMP rather than Convex.jl.

Still to come, each as another way to make the expression's choices:

| Method | Handles | Needs |
| --- | --- | --- |
| Hull reformulation | the same choices, with a tighter relaxation than big-M | a disaggregated copy of each option's variables; hard on Convex.jl expressions |
| DCCP | convex predicates where concave ones are needed, such as outside(p) = norm(p − c) − r | linearising such predicates at the current solution (ForwardDiff), inside the `ConvexConcave` loop |
| GCS | choices anywhere, with affine atoms, through a tighter relaxation than big-M | a graph of convex regions built from the choices over time, and a GCS relaxation in Julia (none exists yet); the largest piece of work |

### Worked examples and tests

All examples use one scalar signal and three affine predicates, so every value below can be checked by hand:

```julia
x = Signal(0:4, [0, 1, 3, 2, 0]; name = :x)   # a scalar signal: x(0..4) = 0, 1, 3, 2, 0
above1(x) = x - 1
above2(x) = x - 2
nonneg(x) = x
outside(x) = abs(x) - 1                         # convex, not concave
```

| # | Spec | Expected normal form | Robustness | Curvature |
| --- | --- | --- | --- | --- |
| 1 | `Always(0, 4, above1.(x))` | Atom above1(x) on \[0, 4\] | −1 | concave |
| 2 | `Eventually(1, 3, above1.(x))` | AtSomeTime τ₁ on \[1, 3\] → Atom above1(x) at τ₁ | 2 | convex |
| 3 | `Always(0, 2, Always(1, 2, above1.(x)))` | Atom above1(x) on \[1, 4\] | −1 | concave |
| 4 | `Always(0, 2, Eventually(0, 1, above1.(x)))` | AtAllTimes τ₁ on \[0, 2\] → AtSomeTime τ₂ on \[τ₁, τ₁ + 1\] → Atom above1(x) at τ₂ | 0 | neither |
| 5 | `¬Always(0, 4, above1.(x))` | AtSomeTime τ₁ on \[0, 4\] → Atom ¬above1(x) at τ₁ | 1 | convex |
| 6 | `Until(1, 3, nonneg.(x), above2.(x))` | AllOf(Atom nonneg(x) on \[0, 1\], UntilNode τ₁ on \[1, 3\], τ₂ on \[1, τ₁\] → (Atom nonneg(x) at τ₂, Atom above2(x) at τ₁))  | 0 | neither |
| 7 | `Always(0, 1, above1.(x)) ∧ Always(1, 3, above1.(x))` | AllOf(Atom above1(x) on \[0, 1\], Atom above1(x) on \[1, 3\]) | −1 | concave |
| 8 | `outside.(x)` | Atom outside(x) at 0 | −1 | convex |
| 9 | `Always(0.5, 2.5, above1.(x))` | Atom above1(x) on \[0.5, 2.5\] | −0.5 | concave |

Concave robustness can be maximised (synthesis) and convex robustness minimised (falsification). Example 4 is the nesting regression test: an implementation that does not shift the inner window returns −1 instead of 0. Example 9 checks that off-grid endpoints are interpolated (x(0.5) = 0.5, x(2.5) = 2.5).

Required tests beyond the table:

- **Solving agrees with the table.** For the concave and convex examples, rebuild x with `X = Convex.Variable(5)`, add `X == [0, 1, 3, 2, 0]`, maximise (concave) or minimise (convex) `robustness(spec)` with Clarabel, and check that the optimum and `evaluate` of the expression match the table within 1e-6. Example 4's robustness is not DCP.
- **The design-doc example runs.** `examples/reach_and_hold.jl` solves, gives a positive optimum, and `evaluate(ρ)` matches it.
- **Errors.** Windows `2, 1` and `-1, 1` throw `ArgumentError`; `Always(0, 5, above1.(x))` throws `ArgumentError` on robustness (outside x's range).
- **LaTeX.** `latexify(spec)` for example 1 is `L"$\Box_{[0,4]}\,\mathrm{above1}(x)$"`, and for example 6 it is `L"$\mathrm{nonneg}(x) \,\mathcal{U}_{[1,3]}\, \mathrm{above2}(x)$"`.
- **Printing.** `normal_form` output for examples 2, 4 and 6 matches the table's text, one node per line.

## Deferred features

Each of these is left out until the trigger in the right-hand column actually happens.

| Feature | Add it when |
| --- | --- |
| DCCP and GCS (see Choices) | A benchmark needs convex predicates maximised, or the mixed-integer solve is too slow |
| Bézier or B-spline signals | Smoothness matters more than exactness for a real use case |
| LaTeX output for normal forms | Users need to typeset normalised specs |
| A simplify function with a fixed set of valid rewrite rules (merging, pruning implied predicates, splitting small disjunctions into separate convex solves) | A natural formula is rejected that a simple rewrite would accept |
| Predicate weights or normalisation helpers | Units mixing causes visibly poor solutions |
| Built-in dynamics or MPC helpers | Never, unless boilerplate becomes painful; Convex.jl already does this |
| Parsing textual specs (Breach- or RTAMT-style strings) | Users need to import existing specs; no single text format is standard |

## Earlier open questions (resolved)

- **Convex.jl or JuMP?** Decided: Convex.jl (see Decisions). It gives predicate curvature checking for free; a later GCS method can revisit this.
- **How is a predicate's curvature found?** Resolved: μ is a pure state function, and applying it to signals fixes each argument's dimension, so `curvature` calls μ on placeholder Convex.jl variables of those shapes and reads the vexity.
- **Separate synthesis and falsification modes?** Resolved: no. Robustness is a Convex.jl expression, so the direction is just `maximize` or `minimize`, as for any other expression, and Convex.jl's DCP check decides whether it is convex.
- **Interval semantics:** Decided: closed intervals throughout, including for `until` (see Decisions).
