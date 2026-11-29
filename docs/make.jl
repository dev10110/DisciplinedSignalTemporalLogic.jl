using Documenter, DisciplinedSTL, Latexify

makedocs(;
    sitename = "DisciplinedSTL.jl",
    modules = [DisciplinedSTL],
    repo = Remotes.GitHub("dev10110", "DisciplinedSignalTemporalLogic.jl"),
    format = Documenter.HTML(;
        prettyurls = get(ENV, "CI", nothing) == "true",
        canonical = "https://dev10110.github.io/DisciplinedSignalTemporalLogic.jl",
        edit_link = "main",
    ),
    pages = ["Home" => "index.md", "API" => "api.md"],
)

# On CI, publish to the gh-pages branch: `dev` from main, a versioned site from each tag.
deploydocs(; repo = "github.com/dev10110/DisciplinedSignalTemporalLogic.jl", devbranch = "main")
