# API

Exported: `AbstractSignal`, `Signal`, `Sampled`, `Always`, `At`, `Eventually`, `Until`, the
connectives `∧ ∨ ¬ →`, `normal_form`, `robustness` and `ConvexConcave`. A predicate applies to
signals with a dot, `μ.(signals...)`, which builds a `Holds`. Everything else (`Holds`,
`Between`, normal-form nodes, `Choice`, `curvature`) is qualified, e.g. `DisciplinedSTL.curvature`.

```@autodocs
Modules = [DisciplinedSTL]
```
