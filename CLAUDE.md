# CLAUDE.md - mlrwp-splice

## What this is

A public repository of ready-made SPLICE claims data sets, the R code that makes them, helpers to
turn them into reserving data (R, pandas, polars), and a Quarto website explaining SPLICE to a new
user. For the Machine Learning in Reserving Working Party; to be published at
`https://github.com/MLRWP/mlrwp-splice`, website at `https://mlrwp.github.io/mlrwp-splice/`.

**Read `PLAN.md` first.** It records every decision so far (data sets, format, layout, licences,
website build) and the build order. It is kept local (git-ignored), not committed.

## Status (2026-12-10)

Steps 1 and 2 done: `R/splice_functions.R` (simulation, covariates, checks, export), verified under
SPLICE 1.1.2 / SynthETIC 1.1.2; `catalogue.csv`, `simulate.R`, `build_catalogue.R`, and the 19
zips built into `data/` with `checksums.txt`. Connected to `https://github.com/MLRWP/mlrwp-splice`
(private until launch); work goes on the `dev` branch.

Step 3 done: the helpers (`R/reserving_functions.R`, `python/splice_pandas.py`,
`python/splice_polars.py`) and `checks_helpers.R`, which requires the three to agree exactly.
Python pins are in `python/requirements.txt` and in `checks_helpers.R`'s `py_require()`.

Step 4 done: the website, 11 pages in `website/`, rendered to
`docs/`. Page 11 (AI assistant) waits for step 6. Pages find the repository root with
`rprojroot` on `.here` (`website/_setup.qmd`), since `here::here()` stops at `website/`.

Next: step 5 of the build order in `PLAN.md` (README, licences, `CITATION.cff`, `CHANGELOG.md`,
`AGENTS.md`).

The CSVs are rounded (money to the cent, other doubles to 6 decimals; `RoundForCsv()`), so they
differ slightly from SPLICE's in-memory output.

SynthETIC 1.1.2 fixed the discarded-seed defect upstream, so `SimulateSplice` no longer forwards the
seed and equals stock `generate_data()` apart from the inflation rate. The `splice-simulation` skill
predates this and still describes the seed trap as current.

## Skills - load before working

User-level skills: `r-coding` before any R or qmd; `splice-simulation` before any simulation code
(its `reference/splice_simulate.R` is the source of the corrected `SimulateSplice`, and its traps
feed the website's "Traps" page); `reserving-dataviz` before any chart.

## Standing rules

- R for the code that makes the data. `=` for assignment, `CamelCase` functions, `snake_case`
  everything else. Do not run `air format`. Keep source files ASCII.
- Python here is for readers, not a fallback: the pandas and polars helpers and the website's Python
  tabs. The website gets its Python environment from `reticulate::py_require()`.
- Paths via `here::here()`; `.here` marks the root. Run everything from this folder.
- Function files (`R/`) carry no `library()` or `source()` calls. Entry points take `name=value`
  arguments.
- Self-contained: read nothing outside this folder except the R library. The theme files were
  copied from `../mlr-blog`; recopy them if the blog's theme changes.
- R packages come from the mlrwp library, `../r-packages`, set in the git-ignored `.Rprofile`.
  Anything that does not read `.Rprofile` (a Quarto render, a script run from elsewhere) needs
  `export R_LIBS=` that library's absolute path.
- Render the website from `website/` (`quarto render`); it writes `../docs`. Do not pass
  `--output`. Compute every number in the prose inline.
- `data/` is build output for the GitHub release and is never committed. `website/_freeze/` and
  `docs/` are committed.
- The R, pandas and polars helpers must agree exactly (`checks_helpers.R`). Change all three
  together.
- Commit only when asked.
