# DisciplinedSTL.jl: Design

Nov 28, 2026 · @Dev

DisciplinedSTL.jl lets users write any STL specification as plain Julia values and, at any point, ask whether it is disciplined: whether maximising its robustness (synthesis) or minimising it (falsification) compiles to convex problems. Disciplined specs compile to Convex.jl; the rest are reported with the exact subformula responsible. Version 1 implements the convex synthesis back end.

## Goals and principles

The library is a thin layer: it owns the STL syntax and the discipline rules, and hands everything numerical to Convex.jl.

- **Any STL in:** every STL operator, including or, implication and until, can be written, stored and combined. Restrictions apply only when compiling, never when writing.
- **Checked on demand:** any formula or subformula can report, at any time, whether it is disciplined for synthesis, for falsification, or both, and if not, which node breaks the rules and why.
- **Textbook notation from day one:** every formula renders as LaTeX in standard STL notation, so a spec can be compared line by line with the formulas in papers and textbooks. This ships in version 1, not later.
- **Convex or explained:** compilation accepts only disciplined formulas. Anything else is refused with that explanation, never silently approximated.
- **Certificates from falsification:** for linear dynamics and affine predicates, falsifying a conjunctive requirement splits into one LP per atom and time. When an LP is infeasible, its dual multipliers prove the requirement cannot be broken there, so a failed falsification becomes a verification with a certificate. This is a core goal; it reuses the same tree and tags, and follows the synthesis back end.
- **Reuse, don't rebuild:** predicate curvature comes from Convex.jl's own DCP analysis. Dynamics, costs and solvers stay entirely in the user's hands.
- **Features on demand:** nothing goes in until a real use case needs it (see Deferred features).

## The disciplined fragment

Discipline is a property of a formula *and a direction*. Synthesis maximises the robustness ρ(φ); falsification minimises it, which is the same as maximising ρ(¬φ) = −ρ(φ). So falsifying φ is synthesising ¬φ, and one set of rules, for maximising robustness, covers both directions. The library checks them from syntax alone.

| Construct | When maximising robustness |
| --- | --- |
| Predicate μ(x) ≥ 0 | Convex if μ is concave (or affine), else Nonconvex. Under a negation μ becomes −μ, so falsification needs μ convex |
| `∧`, Always (a min) | Convex over Convex parts: a min of concave terms. Over a choice, MixedInteger: the choices must be made jointly |
| `∨`, Eventually over a window (a max) | Decomposable: one convex problem per branch, or per time on the check grid, keeping the best |
| Any operator over Between(t, t) | Just a time shift |
| Implication φ → ψ | Rewritten as ¬φ ∨ ψ |
| Until φ U\[a,b\] ψ | A max over the switch time, so Decomposable when its parts are Convex; Convex with a fixed switch time, Between(t, t) |

Every STL formula compiles to a **normal form**, the library's central abstraction. After negations are pushed down to predicates, five node types cover all of STL: `Atom` (a predicate over a window, possibly zero-width), `AllOf`, `AnyOf`, `SomeTime` (there is a τ in a window) and `EveryTime` (for every t in a window). Nested operators shift intervals, so G\[0,5\] G\[1,2\] μ becomes one atom, μ over \[1, 7\]. `EveryTime` only survives when its body contains a choice, as in G\[0,10\] F\[0,2\] μ.

Each direction has its own normal form, `normal_form(spec, Synthesis())` of φ and `normal_form(spec, Falsification())` of ¬φ, and tags are computed per node from it. A tree is Convex exactly when it holds only `AllOf` nodes and atoms with concave predicates and constant intervals; it is Decomposable when its choices (`AnyOf`, `SomeTime`) all sit above its mins. Back ends read the same tagged tree, so adding one never changes the front end.

**Time** has a single type, `Between(a, b)`: a window from a to b, relative to when the enclosing formula is evaluated. Temporal operators take it as their first argument, as in STL's G\[a,b\] φ. There is no separate point type: a single time t is written `Between(t, t)`, the standard STL idiom (F\[t,t\] or G\[t,t\]), and flattening treats zero-width windows as plain shifts. Nesting is window addition (`⊕`), and atoms in the tree carry the resulting absolute windows.

The root formula is evaluated at t = 0 (or at the signal's start time). So times at the top level of a formula are absolute, and times inside a temporal operator are relative to it. The normal form prints absolute times at the top level; under a binder, times are written relative to its variable, e.g. τ₁ + 1.

## Pipeline

Compilation is four short passes, each a pure function.

1. **Build:** translate each operator into nodes, one rule per operator: `∧` becomes `AllOf`, `∨` and `→` become `AnyOf`, `Always` and `Eventually` over a window become `EveryTime` and `SomeTime`, and `Until` becomes a `SomeTime` over its switch time. `¬` negates the subtree it builds by De Morgan (AllOf ↔ AnyOf, EveryTime ↔ SomeTime, μ → −μ), so negations end up on predicates. Robustness is unchanged.
2. **Simplify:** fold and flatten, so nested windows become single atoms. The result is an ordinary value, returned at any point by `normal_form(spec, direction)`, which for falsification builds ¬spec.
3. **Tag:** every node is tagged `Convex`, `Decomposable`, `MixedInteger` or `Nonconvex`. Displaying a normal form shows the tags, so it can be inspected on any formula at any stage of writing it; `tag(spec, dir)` gives the root's tag to code.
4. **Emit:** `compile(spec, Synthesis())` accepts a `Convex` root and, for each atom, adds Convex.jl constraints ρ ≤ μ(x(t)) at the times the time representation requires, returning the robustness variable ρ.

The user then maximises ρ, or constrains ρ ≥ r, alongside their own dynamics and costs, and solves with any conic solver Convex.jl supports.

## API sketch

The whole public surface is one time type, signals, `Holds` and three temporal operators, the connectives `∧ ∨ ¬ →`, the two directions, `normal_form`, `compile`, `evaluate`, and a `latexify` recipe.

```julia
# What users write. Internal types (Instant, Span, Negated, the five node types,
# NotDisciplinedError) are defined in Implementation spec → Data structures.

Between(a, b)                          # a window from a to b after now; 0 ≤ a ≤ b
Signal(times, values; name = :x)       # piecewise linear, t ↦ ℝᵖ; values a Convex.jl expression or numbers

Holds(μ, signals...)                   # μ(states...) ≥ 0, with μ a plain Julia function
¬φ; φ ∧ ψ; φ ∨ ψ; φ → ψ                 # \neg, \wedge, \vee, \to; reduce(∧, φs) for a list
Always(Between(a, b), φ); Eventually(Between(a, b), φ); Until(Between(a, b), φ, ψ)

normal_form(spec, Synthesis())         # the tree maximised (¬spec for Falsification()), with tags
compile(spec, Synthesis())             # (ρ, constraints) for a Convex spec, else NotDisciplinedError
evaluate(spec)                         # numeric robustness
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

ρ, stl_constraints = compile(spec, Synthesis())   # errors with the tagged tree if spec is not Convex for synthesis
dynamics = [P[:, k+1] == P[:, k] + 0.5 * U[:, k] for k in 1:20]
problem = maximize(ρ, [stl_constraints; dynamics; P[:, 1] == [0, 0]; norm(vec(U), Inf) <= 2])
solve!(problem, Clarabel.Optimizer)

evaluate(spec)   # numeric robustness of the solved signals; should match ρ
```

`compile(spec, Synthesis())` finds the signals through the formula, the way a Convex.jl problem finds its variables, and returns a variable ρ with the constraints ρ ≤ μ(…) for every atom and every time its signals need. So ρ is a lower bound on the spec's robustness, and equals it when maximised; constraining ρ ≥ r instead guarantees satisfaction with margin r. It must not be minimised (ρ would run to −∞), which is why falsification gets its own direction, `compile(spec, Falsification())`.

`evaluate(spec)` computes robustness numerically. After a solve it reads the solved values out of the signals, like Convex.jl's `evaluate`; on recorded data the signals simply hold numbers. It walks the same normal form with plain min and max, so checking that `evaluate` agrees with the solved ρ tests the compiler against a direct implementation, nested time included.

The normal form is visible from the first line of user code, with each node's tag, so it shows where convexity is lost:

```julia
julia> spec = Always(Between(0, 10), Holds(stay_left, pos)) ∧ Eventually(Between(2, 6), Holds(near_goal, pos));

julia> normal_form(spec, Synthesis())
AllOf                               MixedInteger
├─ Atom stay_left(pos) on [0, 10]   Convex
└─ SomeTime τ₁ on [2, 6]            Decomposable
   └─ Atom near_goal(pos) at τ₁     Convex
```

`compile` refuses a spec that is not Convex for its direction, naming the subformula responsible:

```julia
julia> compile(spec, Synthesis())
ERROR: NotDisciplinedError: And is MixedInteger for Synthesis.
AllOf                               MixedInteger   ← here
├─ Atom stay_left(pos) on [0, 10]   Convex
└─ SomeTime τ₁ on [2, 6]            Decomposable
   └─ Atom near_goal(pos) at τ₁     Convex
```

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

Version 1 supports one representation, piecewise-linear signals, because it gives exact continuous-time guarantees for free.

The argument: on each segment x(t) is affine in t, so μ(x(t)) is concave in t, and a concave function on an interval attains its minimum at an endpoint. Requiring μ ≥ ρ at the breakpoints therefore enforces it at every instant, so the computed robustness is the exact continuous-time robustness of the interpolated signal, not a lower bound.

Two rules keep this exact:

- Window endpoints need not be breakpoints: they are added to the check times and the signals are interpolated there, which keeps every piece between check times affine.
- The guarantee covers the interpolated signal. Whether that matches the physical system depends on how the user writes the dynamics, which is outside the library.

A `Signal` is a function of time into ℝᵖ: breakpoint times plus values, where the values are any Convex.jl expression (a variable, or an affine expression of inputs) or plain numbers for recorded data. Each signal has its own p and its own grid. A predicate applied to several signals is checked at the union of their breakpoints; every signal is affine on each piece of the merged grid, so exactness carries over. A second representation later (Bézier splines, for smoothness) would be another type with the same two methods: value at a time, and constraints for an atom over a window.

## Implementation spec for version 1

This section is the build contract: where earlier sketches in this document differ from it, this section wins.

### Scope

Version 1 builds the whole front end, the convex synthesis back end, numeric evaluation and LaTeX output. It tags for falsification but does not compile it.

| In version 1 | Not in version 1 |
| --- | --- |
| `Between`, `Signal` (piecewise linear, Convex.jl or numeric values) | Discrete-time and Bézier signals |
| All STL operators, including `∨`, `→`, `Until` | Unbounded windows, past-time operators |
| `normal_form`, with negation normal form, flattening and simplification | Grounding binders into finite `AnyOf`/`AllOf` |
| Tags for `Synthesis()` and `Falsification()` | `compile(spec, Falsification())`, certificates |
| `compile(spec, Synthesis())` for `Convex` specs | MILP, GCS or DCCP back ends |
| `evaluate(spec)` | A simplify pass beyond the rules below |
| `latexify` for formulas, via a package extension | LaTeX for normal forms |

### Decisions

| Question | Decision |
| --- | --- |
| Convex.jl or JuMP | Convex.jl, version 0.16 or later. Predicates return Convex.jl expressions or plain numbers. |
| Interval semantics | Closed everywhere. φ U\[a,b\] ψ means: for some τ in \[a, b\], ψ holds at τ and φ holds on all of \[0, τ\], endpoints included. |
| Allowed windows | `Between(a, b)` requires 0 ≤ a ≤ b (bounded, future-time STL). This also guarantees every span the rules create is non-empty. |
| Evaluation time of the root | t = 0. Every time a spec needs must lie inside each relevant signal's \[first(times), last(times)\], otherwise `ArgumentError`. |
| Window endpoints off the grid | Allowed. Endpoints are added to the evaluation grid and signals are interpolated there; this keeps checks exact (see Compile). |
| Signal names | `Signal(times, values; name = :x)`. Names are used only for printing and LaTeX. |
| Predicate names | `nameof(μ)`, so predicates should be named functions (a lambda prints with its generated name); a negated predicate prints as ¬name. |
| Julia version | 1.9 or later, for package extensions. |
| Connectives | Written only as operators `∧ ∨ ¬ →`; `And`, `Or`, `Not` and `Implies` are internal types. Chains nest as written, `a ∧ b ∧ c` being `(a ∧ b) ∧ c`, so LaTeX shows the grouping; the normal form flattens them. |
| Predicate requirements | Predicates must also accept plain numeric vectors and return a number (needed by evaluate), and should be written as generic, differentiable Julia code, e.g. using LinearAlgebra's norm, so a later DCCP back end can linearise them with ForwardDiff. Version 1 tests the first requirement; the second is documented. |
| Non-convex regions | Write obstacle avoidance as a `∨` of affine Holds (one half-space per face), not as one convex predicate such as outside(p) = norm(p − c, Inf) − r. The `∨` form is MixedInteger, which a MILP back end handles exactly; the single convex predicate is Nonconvex and only DCCP could use it. |

### Data structures

Times in the normal form are written as an anchor plus an offset. Anchor 0 is the root (absolute time); anchor k is the variable bound by the k-th enclosing binder, counting from the root, and each binder node records the anchor it binds. This is how relative time survives inside `SomeTime` and `EveryTime` without ambiguity.

```julia
# time.jl
struct Between
    a::Float64
    b::Float64
    Between(a, b) = 0 <= a <= b ? new(a, b) : throw(ArgumentError("Between needs 0 ≤ a ≤ b, got [$a, $b]"))
end

struct Instant
    anchor::Int        # 0 = root, k = k-th enclosing binder's variable
    offset::Float64
end
struct Span; lo::Instant; hi::Instant; end

shift(i::Instant, d::Real) = Instant(i.anchor, i.offset + d)
window(now::Instant, I::Between) = Span(shift(now, I.a), shift(now, I.b))

# signals.jl
struct Signal{E}
    name::Symbol
    times::Vector{Float64}   # strictly increasing, length ≥ 2
    values::E                # p × length(times): Convex.AbstractExpr or AbstractMatrix{<:Real}
end
Signal(times, values; name::Symbol = :x)   # validates; a vector of values becomes 1 × K
(s::Signal)(t::Real)                       # linear interpolation; ArgumentError outside the time range

# formulas.jl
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
abstract type Node end
struct Atom <: Node; holds::Holds; when::Span; source::Formula; end   # under a negation, holds.μ is Negated
struct AllOf <: Node; children::Vector{Node}; source::Formula; end
struct AnyOf <: Node; children::Vector{Node}; source::Formula; end
struct SomeTime <: Node; anchor::Int; window::Span; child::Node; source::Formula; end
struct EveryTime <: Node; anchor::Int; window::Span; child::Node; source::Formula; end

abstract type Direction end
struct Synthesis <: Direction end
struct Falsification <: Direction end
normal_form(spec, ::Synthesis)       # tree of spec
normal_form(spec, ::Falsification)   # tree of ¬spec

# tags.jl

@enum Tag TagConvex TagDecomposable TagMixedInteger TagNonconvex   # ordered; join = max

tag(spec::Formula, dir::Direction)::Tag   # the root tag of normal_form(spec, dir)
tag(n::Node)::Tag                         # one rule set: every normal form is maximised
offender(root::Node)::Node                # first node responsible for the root's tag

# compile.jl
struct NotDisciplinedError <: Exception
    direction::Direction
    offender::Node   # its `source` is the subformula the user wrote
    root::Node       # the normal form that was compiled
end
```

Tag values carry a Tag prefix in code because Convex is also the name of the Convex.jl module; this document uses the short names Convex, Decomposable, MixedInteger and Nonconvex. Every node keeps `source`, the user formula it came from, so errors point at what the user wrote. Exports: `Holds`, `Always`, `Eventually`, `Until`, `∧ ∨ ¬ →`, `Between`, `Signal`, `Synthesis`, `Falsification`, `normal_form`, `compile` and `evaluate`; everything else, including `tag`, is used qualified.

### Normalisation rules

`normal_form(spec, Synthesis())` computes `simplify(build(spec, Instant(0, 0), 0))`, and `normal_form(spec, Falsification())` is `normal_form(¬spec, Synthesis())`. `build(φ, now, depth)` translates φ evaluated at `now` under `depth` binders; a new binder takes anchor depth + 1, with τ = `Instant(depth + 1, 0)` and σ = `Instant(depth + 2, 0)`. Every output node records the input formula as its `source`.

| Input | Output of `build` |
| --- | --- |
| `Holds(μ, s…)` | `Atom(h, Span(now, now))` |
| `¬φ` | `negate(build(φ))` |
| `φ ∧ ψ …` | `AllOf` of the parts |
| `φ ∨ ψ …` | `AnyOf` of the parts |
| `φ → ψ` | `AnyOf(negate(build(φ)), build(ψ))` |
| `Always(I, φ)` or `Eventually(I, φ)` with a = b | build(φ) at `shift(now, a)`: no node |
| `Always(I, φ)` | `EveryTime(window(now, I), build(φ) at τ)` |
| `Eventually(I, φ)` | `SomeTime(window(now, I), build(φ) at τ)` |
| `Until(I, φ, ψ)` | `SomeTime(window(now, I), AllOf(build(ψ) at τ, EveryTime(Span(now, τ), build(φ) at σ)))`; when a = b the `SomeTime` is dropped, τ is `shift(now, a)` and σ takes anchor depth + 1 |

`negate` works on the built tree before simplification, by De Morgan: `AllOf` ↔ `AnyOf`, `EveryTime` ↔ `SomeTime` (keeping window and anchor), and each atom's μ becomes `Negated(μ)`. So ¬(φ U ψ) becomes `EveryTime(W, AnyOf(¬ψ at τ, SomeTime(Span(now, τ), ¬φ at σ)))`. Negating after simplification would be wrong, because a folded atom over a window means "at every time".

`simplify` then applies these rules bottom-up, in one pass:

1. **Flatten:** an `AllOf` child of an `AllOf`, or an `AnyOf` child of an `AnyOf`, is spliced into its parent.
2. **Distribute:** `EveryTime(W, AllOf(cs))` becomes `AllOf(EveryTime(W, c) for c in cs)`.
3. **Fold:** `EveryTime(W, Atom(h, Span(lo, hi)))` with anchor d becomes `Atom(h, Span(lo′, hi′))`. An endpoint anchored to d is replaced by the matching end of W plus its offset (lo′ = `shift(W.lo, lo.offset)`, hi′ = `shift(W.hi, hi.offset)`); any other endpoint is unchanged. This is exact because spans are never empty (0 ≤ a ≤ b), so their union over the window is one interval.
Distribute and fold are what make compilation exact: every atom of a Convex tree ends up with an explicit span, so its check times include every breakpoint inside it. Merging overlapping atoms with the same predicate would only remove duplicate constraints, so it is deferred (see Deferred features).

Binders that survive keep their anchors, so no renumbering is needed. `Base.show` prints the tree with one node per line (drawn by AbstractTrees.jl): binder variables as τ₁, τ₂, …; an `Instant` as its absolute value (anchor 0) or as τₖ + offset; a span as `at t` when lo = hi, otherwise `on [lo, hi]`.

### Tag rules

Tags are ordered Convex < Decomposable < MixedInteger < Nonconvex, and join is the maximum. An atom's curvature comes first:

1. Build one placeholder `Convex.Variable(p)` per signal of the `Holds`, p being its dimension, and call μ on them. A negated μ is `Negated(μ)`, so this computes −μ and Convex.jl's analysis swaps concave and convex itself.
2. A plain number is **affine**. A scalar Convex.jl expression is classified by `Convex.vexity`: constant or affine is **affine**, concave is **concave**, convex is **convex**, not DCP is **nonconvex**. Anything else is an `ArgumentError` (predicates must return a scalar).

Every normal form is maximised (for falsification, the one of ¬spec), so one rule set serves both directions:

| Node | Tag |
| --- | --- |
| `Atom` | Convex if the predicate is affine or concave, else Nonconvex |
| `AnyOf`, `SomeTime` (a max) | join of Decomposable and the children: one convex problem per branch, or per time on the check grid |
| `AllOf`, `EveryTime` (a min) | join of the children, except that a Decomposable child makes it MixedInteger: a min over choices needs them made jointly |

Decomposable maximisation over a time window checks the grid of breakpoints, which is exact for affine predicates (an affine function of t is maximised at a breakpoint) and a lower bound otherwise. Read back as falsification, this is the original design's rule: minimising a convex predicate over a window checks only breakpoints, a necessary condition.

`tag(spec, dir)` accepts a `Formula` and tags its normal form for `dir`; `tag(node)` tags a node. The **offender** of a tree is the first node in pre-order whose tag equals the root's tag and whose children all have lower tags (or which is an atom).

Displaying a normal form prints each node's tag in a column. `NotDisciplinedError` prints one sentence naming the offender's source formula and its window, for example "Eventually over \[2, 6\] is Decomposable for Synthesis.", adding the predicate's curvature when the offender is an atom, then the tagged tree with `← here` beside the offender.

### Compile, evaluate and LaTeX

**`compile(spec, Synthesis())`**

1. Build the normal form; unless its tag for synthesis is Convex, throw `NotDisciplinedError` with its offender. A Convex root contains only `AllOf` nodes and atoms with absolute spans.
2. Create `ρ = Convex.Variable()` and an empty constraint vector.
3. For each atom with span \[a, b\] and signals S, the check times are T = {a, b} ∪ {t ∈ s.times : a < t < b, s ∈ S}, sorted and deduplicated. Every t in T must lie in every signal's time range, otherwise `ArgumentError` naming the signal and the time.
4. For each t in T, add `ρ <= g(t)`, where g(t) = μ(s₁(t), …) (for a negated atom μ is `Negated`, so this is −μ).
5. Return `(ρ, constraints)`.

This is exact: between consecutive points of T every signal is affine in t, so a concave g is concave along each piece and its minimum lies at a point of T. `compile(spec, Falsification())` throws an error saying it is not implemented in version 1.

**`evaluate(spec)`**

Signals with numeric values are used directly; Convex.jl values are read with `Convex.evaluate` (so after a solve). Let T\* be the sorted union of all breakpoints of all signals in the spec. Robustness is computed on the normal form, with an environment mapping anchors to times:

| Node | Value |
| --- | --- |
| `Atom` over \[lo, hi\] | min over t ∈ (T\* ∩ \[lo, hi\]) ∪ {lo, hi} of g(t) |
| `AllOf` / `AnyOf` | min / max of the children |
| `SomeTime` over W | max over τ ∈ (T\* ∩ W) ∪ {W.lo, W.hi} of the child, with τ bound |
| `EveryTime` over W | min over the same set |

This equals the continuous-time robustness whenever `compile` would accept the spec; otherwise it is robustness with quantified times restricted to that grid. Times outside a signal's range raise `ArgumentError`.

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

An operand that is a conjunction, disjunction, implication or `Until` is wrapped in `\left( … \right)` whenever it sits under another operator. Numbers print in their shortest form, so 4.0 prints as 4.

### Extension invariants and package layout

These keep later features (discrete-time and Bézier signals, falsification, MILP) purely additive:

1. **No grids in the tree.** Normal forms hold real-valued `Instant`s and `Span`s only; snapping to samples happens only inside signal- or back-end-specific code.
2. **Back ends arrive with the second one.** Version 1 has one back end, so `compile(spec, Synthesis())` builds its constraints directly. When MILP lands, `compile` gains a back-end argument, each back end declares the highest tag it accepts for a direction, and signal- and back-end-specific work moves behind one dispatched encoding function per atom.
3. **Guarantees arrive with falsification.** Synthesis on piecewise-linear signals is always exact. Falsification over a window with a non-affine predicate checks only breakpoints, a necessary condition, so `compile(spec, Falsification())` will report how exact its answer is.
4. **Errors are structs.** Callers read `NotDisciplinedError` fields (direction, offender, root), never parse its message.
5. **Grounding is separate.** Expanding binders onto a time grid, `ground(nf, grid)`, will be its own pass, never part of `normal_form`.
6. **Choice fixing is a named operation.** `fix_choices(nf, selection)` will return the tree with each `AnyOf` replaced by one chosen child and each `SomeTime` by its child at one chosen time. The name is reserved; it is implemented with the DCCP back end.
7. **Signal bounds are a planned field.** `Signal` will gain an optional `bounds` keyword (lower and upper bounds per component) for big-M constraints. Version 1 does not accept it, so no code should assume signals are unbounded or bounded.

```
DisciplinedSTL.jl/
  Project.toml                 # deps: Convex, AbstractTrees; weakdeps: Latexify; julia ≥ 1.9
  src/DisciplinedSTL.jl        # module, exports, includes
  src/time.jl                  # Between, Instant, Span
  src/signals.jl               # Signal, interpolation
  src/formulas.jl              # the eight formula types
  src/normal_form.jl           # nodes, directions, build, negate, simplify
  src/tags.jl                  # curvature, tag rules, offender
  src/compile.jl               # compile, NotDisciplinedError
  src/show.jl                  # printing of normal forms (with tags) and of NotDisciplinedError
  src/evaluate.jl
  ext/DisciplinedSTLLatexifyExt.jl
  test/runtests.jl             # one test file per source file; test deps: Test, Clarabel, Latexify, LinearAlgebra
  docs/                        # Documenter.jl site: walkthrough and API reference
  examples/reach_and_hold.jl   # the API sketch example, runnable
```

### Back-end roadmap (after version 1)

Specs whose choices all sit at the top, including BluSTL's tutorial spec ◇\[0,1\] □\[0,2\] |y − w| < 0.1, are Decomposable for synthesis: a first back end can solve one convex problem per branch and time. Specs with a choice under a min, such as obstacle avoidance held over time, are MixedInteger, so these back ends come next, in this order. Each reuses the normal form unchanged.

| Back end | Accepts (synthesis) | How it uses the normal form | Needs |
| --- | --- | --- | --- |
| `MILP()` | MixedInteger with affine atoms (mixed-integer convex with concave atoms) | Ground binders onto the check grid, then give each `AnyOf` binaries: ρ ≤ childᵢ + M(1 − zᵢ), Σzᵢ ≥ 1. Only max nodes need binaries. Stays in Convex.jl | `ground`, signal `bounds` for M, a mixed-integer solver |
| `DCCP()` | Anything, including Nonconvex atoms; local only | Iterate: at the current trajectory pick the best branch of every choice, `fix_choices`, linearise convex predicates, compile with the convex back end, solve, repeat | `fix_choices`, predicate gradients (ForwardDiff), its own solve loop rather than returning constraints |
| `GCS()` | MixedInteger with affine atoms | Ground binders, turn time-ordered choices into a graph of convex regions, solve the GCS relaxation and round | `ground`, a graph-construction pass, a GCS relaxation in Julia (none exists yet); the largest piece of work |

### Worked examples and tests

All examples use one scalar signal and three affine predicates, so every value below can be checked by hand:

```julia
x = Signal(0:4, [0 1 3 2 0]; name = :x)   # x(0..4) = 0, 1, 3, 2, 0
above1(p) = p[1] - 1
above2(p) = p[1] - 2
nonneg(p) = p[1]
outside(p) = abs(p[1]) - 1                 # convex, not concave
H(μ) = Holds(μ, x)
```

| # | Spec | Expected normal form | `evaluate` | Synthesis | Falsification |
| --- | --- | --- | --- | --- | --- |
| 1 | `Always(Between(0, 4), H(above1))` | Atom above1(x) on \[0, 4\] | −1 | Convex | Decomposable |
| 2 | `Eventually(Between(1, 3), H(above1))` | SomeTime τ₁ on \[1, 3\] → Atom above1(x) at τ₁ | 2 | Decomposable | Convex |
| 3 | `Always(Between(0, 2), Always(Between(1, 2), H(above1)))` | Atom above1(x) on \[1, 4\] | −1 | Convex | Decomposable |
| 4 | `Always(Between(0, 2), Eventually(Between(0, 1), H(above1)))` | EveryTime τ₁ on \[0, 2\] → SomeTime τ₂ on \[τ₁, τ₁ + 1\] → Atom above1(x) at τ₂ | 0 | MixedInteger | Decomposable |
| 5 | `¬Always(Between(0, 4), H(above1))` | SomeTime τ₁ on \[0, 4\] → Atom ¬above1(x) at τ₁ | 1 | Decomposable | Convex |
| 6 | `Until(Between(1, 3), H(nonneg), H(above2))` | SomeTime τ₁ on \[1, 3\] → AllOf(Atom above2(x) at τ₁, Atom nonneg(x) on \[0, τ₁\]) | 0 | Decomposable | MixedInteger |
| 7 | `Always(Between(0, 1), H(above1)) ∧ Always(Between(1, 3), H(above1))` | AllOf(Atom above1(x) on \[0, 1\], Atom above1(x) on \[1, 3\]) | −1 | Convex | Decomposable |
| 8 | `H(outside)` | Atom outside(x) at 0 | −1 | Nonconvex | Convex |
| 9 | `Always(Between(0.5, 2.5), H(above1))` | Atom above1(x) on \[0.5, 2.5\] | −0.5 | Convex | Decomposable |

The normal form column is for synthesis; the falsification tags are those of the normal form of ¬spec. Example 4 is the nesting regression test: an implementation that does not shift the inner window returns −1 instead of 0. Example 9 checks that off-grid endpoints are interpolated (x(0.5) = 0.5, x(2.5) = 2.5).

Required tests beyond the table:

- **Compile agrees with evaluate.** For examples 1, 3, 7 and 9, rebuild x with `X = Convex.Variable(1, 5)`, add `X == [0 1 3 2 0]`, maximise ρ with Clarabel, and check `evaluate(spec)` ≈ value(ρ) within 1e-6.
- **Rejection names the culprit.** `compile` on example 2 throws `NotDisciplinedError`; its offender is the `SomeTime` node, whose source is the `Eventually`.
- **The design-doc example runs.** `examples/reach_and_hold.jl` solves, gives ρ > 0, and `evaluate(spec)` matches value(ρ).
- **Errors.** `Between(2, 1)` and `Between(-1, 1)` throw `ArgumentError`; `Always(Between(0, 5), H(above1))` throws `ArgumentError` on compile and evaluate (outside x's range).
- **LaTeX.** `latexify(spec)` for example 1 is `L"$\Box_{[0,4]}\,\mathrm{above1}(x)$"`, and for example 6 it is `L"$\mathrm{nonneg}(x) \,\mathcal{U}_{[1,3]}\, \mathrm{above2}(x)$"`.
- **Printing.** `normal_form` output for examples 2, 4 and 6 matches the table's text, one node per line.

## Deferred features

Each of these is left out until the trigger in the right-hand column actually happens.

| Feature | Add it when |
| --- | --- |
| MILP, then DCCP and GCS back ends (see Back-end roadmap), needed for `Or`, flexible `Eventually` and obstacle avoidance | Planned next: typical specs are MixedInteger for synthesis |
| Bézier or B-spline signals | Smoothness matters more than exactness for a real use case |
| LaTeX output for normal forms | Users need to typeset normalised specs |
| A simplify function with a fixed set of valid rewrite rules (merging, pruning implied predicates, splitting small disjunctions into separate convex solves) | A natural formula is rejected that a simple rewrite would accept |
| Predicate weights or normalisation helpers | Units mixing causes visibly poor solutions |
| Built-in dynamics or MPC helpers | Never, unless boilerplate becomes painful; Convex.jl already does this |
| Parsing textual specs (Breach- or RTAMT-style strings) | Users need to import existing specs; no single text format is standard |

## Earlier open questions (resolved)

- **Convex.jl or JuMP?** Decided: Convex.jl (see Decisions). It gives predicate curvature checking for free; a later MILP or GCS back end can revisit this.
- **How does tagging see a predicate's curvature?** Resolved: μ is a pure state function, and applying it to signals fixes each argument's dimension, so tagging calls μ on placeholder Convex.jl variables of those shapes and reads the vexity.
- **Interval semantics:** Decided: closed intervals throughout, including for `until` (see Decisions).
