module DisciplinedSTLLatexifyExt

using DisciplinedSTL:
    Formula, Holds, Not, And, Or, Implies, Always, Eventually, Until, Between, fmt
import Latexify

esc(s) = replace(string(s), "_" => "\\_")
win(I::Between) = "_{[$(fmt(I.a)),$(fmt(I.b))]}"
function op(φ)   # an operand: compound formulas are wrapped in parentheses
    φ isa Union{And,Or,Implies,Until} || return tex(φ)
    "\\left( $(tex(φ)) \\right)"
end

tex(φ::Holds) =
    "\\mathrm{$(esc(nameof(φ.μ)))}(" * join((esc(s.name) for s in φ.signals), ", ") * ")"
tex(φ::Not) = "\\neg " * op(φ.arg)
tex(φ::And) = join(op.(φ.args), " \\wedge ")
tex(φ::Or) = join(op.(φ.args), " \\vee ")
tex(φ::Implies) = op(φ.lhs) * " \\rightarrow " * op(φ.rhs)
tex(φ::Always) = "\\Box$(win(φ.when))\\," * op(φ.arg)
tex(φ::Eventually) = "\\Diamond$(win(φ.when))\\," * op(φ.arg)
tex(φ::Until) = op(φ.lhs) * " \\,\\mathcal{U}$(win(φ.when))\\, " * op(φ.rhs)

Latexify.latexify(φ::Formula; kw...) = Latexify.LaTeXString("\$" * tex(φ) * "\$")

end
