# AGENTS.md - mlrwp-splice

Instructions for coding agents (and people) working on this repository. For using the data in your
own project, see the README and the website instead.

## What this is

Ready-made SPLICE claims data sets for reserving research, the R code that makes them, helpers that
turn them into reserving data in R, pandas and polars, and a Quarto website explaining SPLICE to a
new user. Built for the Machine Learning in Reserving Working Party. Repository
`https://github.com/MLRWP/mlrwp-splice`, website `https://mlrwp.github.io/mlrwp-splice/`.

## Layout

| Path | What |
|---|---|
| `R/splice_functions.R` | `simulate_splice()` and the covariate, check and export functions. Definitions only. |
| `R/reserving_functions.R` | The R helpers: `read_splice()`, `cut_at_valuation()`, `build_quarterly_snapshot()`, `build_triangle()`, `actual_outstanding()`. Definitions only. |
| `python/splice_pandas.py`, `python/splice_polars.py` | The same helpers in pandas and polars. |
| `python/requirements.txt` | The Python versions the helpers are checked against. |
| `simulate.R` | Entry point: one data set from arguments. |
| `build_catalogue.R` | Entry point: every data set in `catalogue.csv`, with checks; writes `checksums.txt`. |
| `checks_helpers.R` | Entry point: the R helpers are right, and R, pandas and polars agree exactly. |
| `.here` | Marks the repository root for `here::here()`. |
| `catalogue.csv` | The data sets. The first nine columns are edited by hand; the build fills in the rest. |
| `checksums.txt` | SHA-256 of each zip. |
| `skills/mlrwp-splice/SKILL.md` | The public Agent Skill for people using the data with an AI assistant. Points to the code and the site; holds no code. Zipped into the release as `mlrwp-splice.zip`. |
| `website/` | The Quarto website source: one `.qmd` per page, `_quarto.yml` (navbar, theme, `llms-txt`), `_theme/`, `Images/` and `footer.html` (copied from the MLRWP blog). |
| `website/_setup.qmd` | Included by every page with code: finds the root, loads the helpers, pins Python. |
| `website/_R/plot_functions.R` | The chart functions. Definitions only. |
| `docs/` | The rendered website, served by GitHub Pages. Committed, with an empty `.nojekyll` (without it GitHub runs Jekyll, which fails on the BibTeX braces in the citing page). |
| `website/_freeze/` | Stored results of the website's code. Committed. |
| `data/` | Build output: the data set zips and the skill zip, uploaded to a GitHub release. Never committed. |
| `README.md`, `CHANGELOG.md`, `CITATION.cff` | For users. The README's catalogue table is generated from `catalogue.csv`. |
| `LICENSE`, `LICENSE-data` | GPL-3 for the code; CC BY 4.0 for the data, the docs and the skill. |
| `CLAUDE.md` | One line that imports this file, for Claude Code. |

## Building

Run everything from the repository root (marked by `.here`).

```sh
Rscript build_catalogue.R                      # every data set (about 15 minutes), for release v0.1
Rscript build_catalogue.R only=<id>,<id>       # just these zips; catalogue.csv and checksums.txt untouched
Rscript simulate.R complexity=5 seed=42 claims=1500 inflation=0 covariates=3
Rscript checks_helpers.R                       # about 20 seconds; reads=all also reads all 19 sets
cd website && quarto render                    # the website, into ../docs
cd skills && zip -r -X ../data/mlrwp-splice.zip mlrwp-splice   # the skill zip; its root must be the folder
```

- R packages: data.table, SPLICE 1.1.2, SynthETIC (1.1.2 or later: earlier versions cannot
  reproduce covariates from a seed), digest, jsonlite, here, rprojroot, reticulate, plotly,
  ggplot2, knitr, scales. A `zip` program on the path.
- If R packages live in a library that R does not find by itself, export `R_LIBS` to it before
  `quarto render` or any script run from elsewhere.
- Python for `checks_helpers.R` and the website comes from `reticulate::py_require()` (uv), with the
  versions pinned in `python/requirements.txt`.

## Rules

- **The R, pandas and polars helpers must agree exactly.** Change all three together, then run
  `Rscript checks_helpers.R` (and `reads=all` after a change to reading). It compares every table
  and column type. Sums are done in whole cents; polars converts cents to dollars through numpy,
  because polars divides by a constant by multiplying by its reciprocal.
- **Nothing that changes a published CSV goes out without a new version** (see `CHANGELOG.md`):
  before v1.0 the next v0.x draft, from v1.0 on a major version. `build_catalogue.R` checks every set against known row counts and paired properties; a failed
  check stops the build.
- **`data/` is never committed.** The zips go to a GitHub release.
- **One base URL for downloads**, `https://github.com/MLRWP/mlrwp-splice/releases/download`,
  repeated in `build_catalogue.R`, `R/reserving_functions.R` and both Python files. Change all four.
- **Python pins** are in `python/requirements.txt`, `checks_helpers.R` and `website/_setup.qmd`.
  Change all three.
- **R style**: `=` for assignment; `snake_case` for everything, function names included, so the R
  helpers have the same names as the Python ones. (This departs on purpose from a CamelCase
  convention for R functions; do not change it back.) Files in `R/` hold definitions only: no `library()` or `source()` calls. Entry points take
  `name=value` arguments and refuse unknown ones. Paths through `here::here()`. Do not run
  `air format` (it enforces `<-`). Keep source files ASCII.
- **The skill describes the code, so check it when the code changes**: function names, arguments,
  columns and conventions in `skills/mlrwp-splice/SKILL.md` must match the helpers.
- **The repository is self-contained**: nothing reads outside it except the R and Python libraries.
- **Loop over `catalogue.csv`'s ids, never over the files in `data/`**: `data/` also holds the skill
  zip and a build log.
- **Keep the README's catalogue table in step with `catalogue.csv`**: regenerate it when the
  catalogue changes.
- **Do not commit or push unless asked.**

## The website

- Render from `website/` with `quarto render`; it writes `../docs`. Do not pass `--output`.
- Every render prints two warnings, both expected because `docs/` is outside the Quarto project
  (GitHub Pages needs it at the repository root): "Refusing to remove directory .../docs/site_libs
  since it is not a subdirectory of the main project directory" and "Quarto did not expect the path
  configuration being used in this project, and strange behavior may result". Quarto writes the new
  library files over the old ones instead of clearing the folder, so a library the site stops using
  can stay behind; to clean up, delete `docs/site_libs` and render again. Any other warning matters.
- `execute: freeze: auto`: a page's code re-runs only when its source changes. A change to `R/` or
  `python/` does not re-run anything; render the affected pages one at a time
  (`quarto render page.qmd`, which always runs the code), then the whole site.
- Pages with code include `_setup.qmd`, which finds the repository root with `rprojroot` on `.here`
  (`here::here()` stops at `website/`, because of `_quarto.yml`), loads the helpers and reads the
  data from `data/`. The code shown to readers downloads from the release (`eval: false`); hidden
  chunks read the local zips.
- **Compute every number in the prose inline**, from the data. Where prose states a direction ("the
  chain ladder over-forecasts"), add a `stopifnot()` so a change in the data stops the render.
- Show R, pandas and polars in `::: {.panel-tabset group="language"}` tabs. Import the Python
  modules under different names (`sp`, `sl`) and use different variable names (`data_pd`,
  `data_pl`): every Python chunk on a page shares one session.
- A `$` in a table header or inline output starts a formula: write `\\$`.
- Charts use `website/_R/plot_functions.R`: actuals black and on top, benchmarks grey and dotted or
  dashed, a white plot background (for the dark theme). Aggregate before plotting.
- Session information is on one page, `session-info.qmd`, last in the Reference menu; other pages do
  not end with their own. A package the site starts to use goes into that page too.
- Check after rendering: no `cell-output-error` or `cell-output-stderr` blocks in `docs/*.html`, and
  no `class="math` where none is meant.

## Releasing

A release is a git tag on `main` with the assets attached: the 19 data set zips, `checksums.txt`
(the helpers check downloads against it) and `mlrwp-splice.zip`. Before one:

- Build everything in full (`only=` leaves `checksums.txt` stale), then from inside `data/`,
  `shasum -a 256 -c ../checksums.txt`.
- Date the release in `CHANGELOG.md` and set `version` and `date-released` in `CITATION.cff`.
- A new tag means changing the default `release` in `build_catalogue.R`, `R/reserving_functions.R`
  and both Python files, and the tag named in `README.md`, `website/` (citing, AI assistant) and
  the skill; then rebuild `catalogue.csv`'s links and re-render the site.
- The SPLICE, SynthETIC, R and data.table versions are typed into `README.md`, `CHANGELOG.md` and
  the skill; the website reads them from the zips' `metadata.json`. A rebuild under new versions
  means updating those three by hand.
- Old releases stay as they were, so work that names a version can still be reproduced.

## Facts that are easy to get wrong

- The files hold the future, which is the hold-out. `cut_at_valuation()` and `build_triangle()` stop
  at the valuation; `build_quarterly_snapshot()` runs every claim to settlement, and its last five
  columns (`settlement_time`, `settlement_period`, `setldel`, `ultimate`, `claim_size_uninflated`)
  are the claim's ending on every row. Every other snapshot column uses only what was known at the
  row's quarter end, so `quarter <= v` reproduces the claims as known at valuation v.
- The CSVs are rounded: money to the cent, other numbers to 6 decimal places. They differ from
  SPLICE's in-memory output by less than a cent.
- Time is in quarters; quarter *q* is (*q* - 1, *q*], and anything at time <= *v* is known at
  valuation *v*. Notification and settlement times come from a claim's first and last incurred rows.
- `claim_no` runs quarter by quarter of occurrence. The helpers add `claim_id`, in notification
  order; the cut drops `claim_no`, whose gaps count the unreported claims.
- `simulate_splice()` equals SPLICE's `generate_data()` apart from the economic inflation rate
  (verified with `check_against_stock()`). Never pass a NULL base-inflation vector to SPLICE: it
  discards superimposed inflation too. One covariate needs the inert `dummy` factor.
