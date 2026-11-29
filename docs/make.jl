using Documenter, DisciplinedSTL, Latexify

makedocs(;
    sitename = "DisciplinedSTL.jl",
    modules = [DisciplinedSTL],
    format = Documenter.HTML(;
        prettyurls = get(ENV, "CI", nothing) == "true",
        edit_link = nothing,
        repolink = "",
    ),
    remotes = nothing,
    pages = ["Home" => "index.md", "API" => "api.md"],
)
