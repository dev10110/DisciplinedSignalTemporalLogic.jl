module DisciplinedSTLLatexifyExt

using DisciplinedSTL:
    Formula, Holds, Not, And, Or, Implies, Always, Eventually, Until, Between, pname, fmt
import Latexify

esc(s) = replace(string(s), "_" => "\\_")
win(I::Between) = "_{[$(fmt(I.a)),$(fmt(I.b))]}"
op(φ) = φ isa Union{And,Or,Implies,Until} ? "\\left( $(tex(φ)) \\right)" : tex(φ)

tex(φ::Holds) =
    "\\mathrm{$(esc(pname(φ.μ)))}(" * join((esc(s.name) for s in φ.signals), ", ") * ")"
tex(φ::Not) = "\\neg " * op(φ.arg)
tex(φ::And) = join(op.(φ.args), " \\wedge ")
tex(φ::Or) = join(op.(φ.args), " \\vee ")
tex(φ::Implies) = op(φ.lhs) * " \\rightarrow " * op(φ.rhs)
tex(φ::Always) = "\\Box$(win(φ.when))\\," * op(φ.arg)
tex(φ::Eventually) = "\\Diamond$(win(φ.when))\\," * op(φ.arg)
tex(φ::Until) = op(φ.lhs) * " \\,\\mathcal{U}$(win(φ.when))\\, " * op(φ.rhs)

Latexify.latexify(φ::Formula; kw...) = Latexify.LaTeXString("\$" * tex(φ) * "\$")

end
