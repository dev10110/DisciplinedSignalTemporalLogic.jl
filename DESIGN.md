# DisciplinedSTL.jl: Design

Nov 28, 2026 · @Dev

DisciplinedSTL.jl lets users write any STL specification as plain Julia values and get its robustness as a Convex.jl expression. Maximising it synthesises signals that satisfy the spec; minimising it falsifies the spec. As for any Convex.jl expression, its curvature decides which of the two is a convex problem, and the normal form shows, node by node, where that curvature comes from.

This document records what the library is for and why it is built the way it is. The code and its docstrings are the reference for what it does; the tests hold the worked examples.

## Goals and principles

The library is a thin layer: it owns the STL syntax and the translation of robustness into min and max, and hands everything numerical, including the convexity check, to Convex.jl.

- **Any STL in:** every STL operator, including or, implication and until, can be written, stored and combined. Restrictions apply only when solving, never when writing.
- **Checked on demand:** any formula can show, at any time, the curvature of its robustness and of every subformula's, so it is clear whether it can be maximised, minimised, or neither, and which node decides that.
- **Textbook notation from day one:** every formula renders as LaTeX in standard STL notation, so a spec can be compared line by line with the formulas in papers and textbooks.
- **Convex or refused, unless asked:** robustness is an ordinary Convex.jl expression, so Convex.jl's DCP rules refuse a non-convex problem; nothing is silently approximated. A spec that needs discrete choices is solved only when the user gives a big-M constant, which turns them into binaries for a mixed-integer solver (see Choices).
- **Certificates from falsification:** for linear dynamics and affine predicates, falsifying a conjunctive requirement splits into one LP per atom and time. When an LP is infeasible, its dual multipliers prove the requirement cannot be broken there, so a failed falsification becomes a verification with a certificate. This is a core goal and reuses the same normal form.
- **Reuse, don't rebuild:** curvature comes from Convex.jl's own DCP analysis, mins from its `minimum` atom, and branch and bound from the user's mixed-integer solver. Dynamics, costs and solvers stay entirely in the user's hands.
- **Plain Julia, no macros:** predicates are ordinary functions, formulas ordinary values, and the only syntax the library adds is the dot that applies a predicate to signals.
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

Every STL formula has a **normal form**, the library's central abstraction. After negations are pushed down to predicates, seven node types cover all of STL: `Atom` (a predicate over an interval, possibly a single time), `AllOf`, `AnyOf`, `AtSomeTime` (for some τ in a window), `AtAllTimes` (for every τ in a window), and for until, `UntilNode` and its negation `ReleaseNode`. A node's curvature is that of its robustness by the table above, and these are Convex.jl's own values, so the printed tree explains Convex.jl's verdict node by node.

Nested operators fold as the tree is built: an always over an atom sweeps the atom's interval across the window, so G\[0,5\] G\[1,2\] μ becomes one atom, μ over \[1, 7\], and an always over an `AllOf` distributes over its children. Folding is what makes concave robustness exact (every atom of a concave tree ends up with an explicit interval, so the times checked include every sample time inside it), so `AtAllTimes` only survives when its body contains a choice, as in G\[0,10\] F\[0,2\] μ. Flattening nested `AllOf`s or merging overlapping atoms would change neither robustness nor curvature, so the normal form keeps the nesting as written.

**Time** is plain numbers: temporal operators take their window as their first two arguments, `Always(a, b, φ)` for STL's G\[a,b\] φ, a window from a to b relative to when the enclosing formula is evaluated. A single time t is `At(t, φ)`, which is `Always(t, t, φ)`, the standard STL idiom (G\[t,t\]), and normalisation treats single-time windows as plain shifts.

Every time is relative to "now". Temporal operators quantify over time like nested loops: G\[0,2\] F\[0,1\] μ is "for every τ₁ in \[0, 2\], for some τ₂ in \[τ₁, τ₁ + 1\], μ holds at τ₂". At the top, now is the time the spec is evaluated at (`robustness(spec; at = 0)`); under an operator, now is the time that operator is trying. So the normal form stores windows exactly as users write them, and the τ names only appear when printing: times under the k-th enclosing operator print as τₖ + c, and top-level times as plain numbers. The one stretch of time that needs two references, from the start of an until's window to its switch time, is held by `UntilNode` itself.

## Pipeline

Two short passes, each a pure function.

1. **Normal form:** translate each operator into nodes, one rule per operator, negating subtrees by De Morgan (AllOf ↔ AnyOf, AtAllTimes ↔ AtSomeTime, UntilNode ↔ ReleaseNode, μ ↔ −μ) so negations end up on predicates, and folding as it goes. The result is an ordinary value, returned by `normal_form(spec)` and printed with each node's curvature.
2. **Robustness:** walk the tree with a numeric now, taking the min (`AllOf`, `AtAllTimes`, an atom over the times in its interval) or the best (`AnyOf`, `AtSomeTime`, an until's switch time) of the children. Mins are Julia's `minimum`, which Convex.jl extends through its `min` atom; bests are `Choice`s (see Choices). An operator tries the signals' times in its window and evaluates its child with now at each. Until and release keep a running min (or best) of their lhs over the times so far, so they are linear in the number of times.

The user then maximises or minimises `robustness(spec)`, or constrains it (≥ r guarantees satisfaction with margin r), alongside their own dynamics and costs, and solves with any solver Convex.jl supports.

## API sketch

The whole public surface is signals, predicates applied to them with a dot, four temporal operators, the connectives `∧ ∨ ¬ →`, `normal_form`, `robustness` (with a big-M keyword for specs with choices), `ConvexConcave` for solving those locally, and a `latexify` recipe.

```julia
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

Using it alongside Convex.jl (`examples/reach_and_hold.jl`):

```julia
using DisciplinedSTL, Convex, Clarabel, LinearAlgebra

pos = Signal(0:0.5:10; dims = 2, name = :pos)     # piecewise linear, t ↦ ℝ², to design
acc = Sampled(0:0.5:9.5; dims = 2, name = :acc)   # held over each step

stay_left(p) = 9 - p[1]
near_goal(p) = 1 - norm(p - [8, 8], Inf)
spec = Always(0, 10, stay_left.(pos)) ∧ At(6, near_goal.(pos))

ρ = robustness(spec)                              # concave, so it can be maximised
P, U = pos.values, acc.values                     # their samples, one per column
dynamics = [P[:, k+1] == P[:, k] + 0.5 * U[:, k] for k in 1:20]
problem = maximize(ρ, [dynamics; pos(0) == [0, 0]; norm(vec(U), Inf) <= 2])
solve!(problem, Clarabel.Optimizer)
problem.optval   # the robustness of the solution; evaluate(ρ) reads the same value
```

`robustness(spec)` finds the signals through the formula, the way a Convex.jl problem finds its variables. Minimising a concave robustness, or maximising a convex one, is refused by Convex.jl like any other non-DCP problem. On recorded data the signals hold numbers, so `robustness(spec)` is itself a number.

The normal form shows where convexity is lost:

```julia
julia> normal_form(Always(0, 10, stay_left.(pos)) ∧ Eventually(2, 6, near_goal.(pos)))
AllOf                               NotDcp
├─ Atom stay_left(pos) on [0, 10]   Concave
└─ AtSomeTime τ₁ on [2, 6]          NotDcp
   └─ Atom near_goal(pos) at τ₁     Concave
```

Here the eventually is a max over times of a concave predicate, which is neither concave nor convex: reaching the goal at some time is a discrete choice.

Formulas render as LaTeX through a Latexify.jl recipe loaded as a package extension, so Latexify stays an optional dependency. `Always` renders as □, `Eventually` as ◇ and `Until` as 𝒰, each with its window as a subscript, and the formula renders as written, nesting and all, so it can be checked against a paper.

**Predicates apply to signals by broadcasting.** `μ.(args...)` with a signal among the arguments is Julia's broadcasting, over the times of the signal, and the library's broadcast style turns it into the formula μ(args...) ≥ 0, with each signal standing for its value at the time checked and the other arguments passed as they are. So one definition of μ, on values, serves both as the predicate (unit-testable on numbers, `stay_left([3, 4]) == 6`) and, dotted, as the formula, and its name comes from `nameof(μ)` with no repetition. Parameters are arguments rather than closures, so the normal form prints an atom as its call, `right_of(pos, 7)`. Without the dot, μ runs on the signal itself and fails inside μ; an error hint then says to write `μ.(signal)`. Only a single dotted call is a predicate: fused arithmetic such as `9 .- first.(pos)` is not supported.

Because predicates are plain functions and formulas are plain values, users build their own vocabulary with ordinary Julia, e.g. `inside(pos, rect)` as a `∧` of its four faces, and reuse one predicate across signals and parameters, e.g. `near.(car1, goal)` and `near.(car2, home)`.

## Time representation

A signal (an `AbstractSignal`) is anything that answers two questions: its value at a time, `s(t)`, and which times in a window \[lo, hi\] decide a predicate of it there, `times(s, lo, hi)`. Robustness only asks these, so each representation brings its own semantics. There are two. **Piecewise-linear** signals (`Signal`, the default) give exact continuous-time guarantees for free; **sampled** signals (`Sampled`) give discrete-time STL, where only the samples count, as in stlpy.

The piecewise-linear argument: on each segment x(t) is affine in t, so a concave μ(x(t)) is concave in t, and a concave function on an interval attains its minimum at an endpoint. The min of μ over the sample times (and the window's ends) is therefore its min over every instant, so concave robustness is the exact continuous-time robustness of the interpolated signal, not a bound.

Two rules keep this exact:

- Window endpoints need not be sample times: they are added to the times checked and the signals are interpolated there, which keeps every piece between checked times affine.
- The guarantee covers the interpolated signal. Whether that matches the physical system depends on how the user writes the dynamics, which is outside the library.

Both are given by samples, values at sample times (a vector for a scalar signal, a p × K matrix otherwise), where the values are any Convex.jl expression (a variable, or an affine expression of inputs) or plain numbers for recorded data. Each signal has its own p and its own sample times. A predicate applied to several signals is checked at the union of their times; every piecewise-linear signal is affine on each piece of the merged grid, so exactness carries over. Quantified times (an eventually's, an always's around a choice) are restricted to the spec's signals' times: when minimising a max over a window, this is exact for affine predicates and a lower bound otherwise.

Further representations fit the same interface. A piecewise-linear signal with jumps checks the values just before and after each jump. A Bézier (or B-spline) signal cannot be decided by finitely many times, but its curve over \[lo, hi\] lies in the convex hull of its control points there, so checking a concave predicate at those points gives a guaranteed lower bound; that needs the interface to return the values to check rather than times. That generalisation waits for Bézier signals.

## Decisions

| Question | Decision |
| --- | --- |
| Convex.jl or JuMP | Convex.jl, version 0.16 or later: it gives predicate curvature checking for free. Predicates return Convex.jl expressions or plain numbers. A later GCS method could revisit this. |
| Direction | Not a library concept: robustness is an expression, and the user maximises it (synthesis) or minimises it (falsification). Convex.jl's DCP check decides whether that is convex. |
| Interval semantics | Closed everywhere. φ U\[a,b\] ψ means: for some τ in \[a, b\], ψ holds at τ and φ holds on all of \[0, τ\], endpoints included. |
| Allowed windows | 0 ≤ a ≤ b (bounded, future-time STL). This also guarantees every interval the folding creates is non-empty. |
| Evaluation time of the root | `at`, 0 by default. Every time a spec needs must lie inside each relevant signal's range, otherwise `ArgumentError`. |
| Predicate curvature | μ is called on placeholder Convex.jl variables shaped like its signals' values, and Convex.jl's vexity of the result is the predicate's curvature. A negated predicate computes −μ, so Convex.jl swaps concave and convex itself. |
| Predicate names | `nameof(μ)`, printed with the arguments as a call: signals by name, other arguments as they are, e.g. `right_of(pos, 7)`; negated, ¬right_of(pos, 7). Predicates should be named functions; a closure prints as an anonymous function. |
| Predicate requirements | Predicates must also accept plain numeric values and return a number (for robustness on recorded data), and should be generic, differentiable Julia code, e.g. using LinearAlgebra's norm, so a later DCCP method can linearise them with ForwardDiff. |
| Connectives | Written only as operators `∧ ∨ ¬ →`. Chains nest as written, `a ∧ b ∧ c` being `(a ∧ b) ∧ c`, and both LaTeX and the normal form show the grouping; `∧(a, b, c)` (or `∧(φs...)`) is one conjunction of three. |
| Non-convex regions | Write obstacle avoidance as `¬inside(pos, obstacle)` with inside a `∧` of affine faces, so its negation is a `∨` of half-spaces, not as one convex predicate such as outside(p) = norm(p − c, Inf) − r. Under a requirement held over time the `∨` form needs a discrete choice, which a mixed-integer solver makes exactly; the single convex predicate cannot be maximised at all and only DCCP could use it. |
| Evaluating robustness | The library does not extend Convex.jl's `evaluate`: after a solve, `evaluate(robustness(spec))` is the true robustness of the solution. Convex.jl 0.16 fails on an expression that indexes a one-element value (`p[1]` on a 1 × K signal), so one-dimensional signals should be scalar signals. |
| Julia version | 1.10 (the long-term support release) or later; CI tests both 1.10 and the latest release. |

## Choices

Specs with a choice under a requirement, such as G\[0,10\] F\[0,2\] μ or obstacle avoidance held over time, have robustness that is neither concave nor convex. Every max in robustness (an `AnyOf`, an `AtSomeTime`, the switch time of an `UntilNode`, the inner best of a `ReleaseNode`) is built by `best_of` as a `Choice`, a Convex.jl atom over its options. By default it is Convex.jl's max (convex: t ≥ every option), so convex specs behave exactly as if it were. `robustness(spec; M)` sets a big-M constant on every choice in the expression, which turns each into a choice of one option with binary weights, t ≤ option i + M(1 − zᵢ) with ∑zᵢ = 1: concave in the options, so DCP-valid only where robustness is maximised, and Convex.jl's own check refuses it anywhere else (minimising it, or a constraint ρ ≤ r). `evaluate(ρ)` stays the true max.

Two ways to make the choices, both by the optimizer passed to `solve!`:

| `solve!(problem, …)` | How | Finds | Scales |
| --- | --- | --- | --- |
| a mixed-integer optimizer | branch and bound on the binary weights: HiGHS for affine predicates, Pajarito (outer approximation with HiGHS and Clarabel) or a commercial solver for conic ones | the best | exponentially in the number of choices, at worst |
| `ConvexConcave(optimizer)` | relax the weights to \[0, 1\] and solve; then repeatedly fix each choice to its best option at the current solution and solve that concave problem, until the robustness stops improving | a local best, never worse than its start | one convex solve per step |

`ConvexConcave` is the base for DCCP, which adds linearising convex predicates to the same loop, so it is kept for larger problems even though mixed-integer solves today's benchmarks (`examples/stlpy.jl`). To falsify a spec, maximise the robustness of its negation, whose choices are the original's requirements.

Tried and dropped:

- **A hand-written branch and bound** over the relaxation: with big-M weights the relaxation bounds nothing until nearly every choice is made, so it enumerated, and mixed-integer solvers already do the same search with presolve and cuts.
- **A `MixedInteger(optimizer)` type**, which set M on the problem's choices for one solve and reset them: the keyword does the same, and the optimizer is passed as it is.
- **Indicator constraints and DisjunctiveProgramming.jl** in place of big-M: indicators need no M, and Gurobi, CPLEX and SCIP take them natively, but HiGHS lacks them and MathOptInterface's bridge to big-M needs variable bounds; DisjunctiveProgramming.jl (big-M, hull and indicator reformulations of disjunctions) is built on JuMP rather than Convex.jl.

Still to come, each as another way to make the expression's choices:

| Method | Handles | Needs |
| --- | --- | --- |
| Indicators | the same choices, with no M, on solvers that support them | adding the indicator constraint to the model inside `Choice`, as Convex.jl has no curvature rule for it |
| Hull reformulation | the same choices, with a tighter relaxation than big-M | a disaggregated copy of each option's variables; hard on Convex.jl expressions |
| DCCP | convex predicates where concave ones are needed, such as outside(p) = norm(p − c) − r | linearising such predicates at the current solution (ForwardDiff), inside the `ConvexConcave` loop |
| GCS | choices anywhere, with affine atoms, through a tighter relaxation than big-M | a graph of convex regions built from the choices over time, and a GCS relaxation in Julia (none exists yet); the largest piece of work |

## Extension invariants

These keep later features (Bézier signals, certificates, other ways to make choices) purely additive:

1. **No grids in the tree.** Normal forms hold relative windows only; snapping to samples happens only when robustness is computed.
2. **Choices live in the expression.** Every max of robustness is a `Choice` atom inside the Convex.jl expression, so a later method for making choices needs only the expression or the problem, not the normal form.
3. **Signal bounds are a planned field.** `Signal` may gain an optional `bounds` keyword (lower and upper bounds per component) to derive tight big-M constants instead of the user's `M`. No code should assume signals are unbounded or bounded.

## Deferred features

Each of these is left out until the trigger in the right-hand column actually happens.

| Feature | Add it when |
| --- | --- |
| Indicators, hull, DCCP and GCS (see Choices) | M is hard to choose, a benchmark needs convex predicates maximised, or the mixed-integer solve is too slow |
| Bézier or B-spline signals, signals with jumps | Smoothness matters more than exactness for a real use case |
| Unbounded windows, past-time operators | A real spec needs them |
| LaTeX output for normal forms | Users need to typeset normalised specs |
| A simplify function with a fixed set of valid rewrite rules (merging, pruning implied predicates, splitting small disjunctions into separate convex solves) | A natural formula is rejected that a simple rewrite would accept |
| Predicate weights or normalisation helpers | Units mixing causes visibly poor solutions |
| Built-in dynamics or MPC helpers | Never, unless boilerplate becomes painful; Convex.jl already does this |
| Parsing textual specs (Breach- or RTAMT-style strings) | Users need to import existing specs; no single text format is standard |
