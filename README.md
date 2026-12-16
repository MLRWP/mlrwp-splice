# mlrwp-splice

Ready-made simulated claims data sets for reserving research, the R code that makes them, and
helpers that turn them into reserving data in R, pandas and polars. Built for members of the
[Machine Learning in Reserving Working Party](https://institute-and-faculty-of-actuaries.github.io/mlr-blog/)
(MLRWP), so the Working Party has common data sets to work on and compare results across; shared
more widely in case it helps others.

**Website: <https://mlrwp.github.io/mlrwp-splice/>**, with a quick start, how SPLICE works, the
data dictionary and worked examples in all three languages.

## Built on SPLICE and SynthETIC

Every data set here was simulated by **SPLICE**, which builds on **SynthETIC**. The simulators are
their authors' work; this repository runs them with fixed settings and packages the results.
Please cite their papers whenever you use the data:

- **SPLICE** (Benjamin Avanzi, Greg Taylor, Melantha Wang; R package also William Ho).
  Avanzi, B., Taylor, G., Wang, M. (2023). SPLICE: A synthetic paid loss and incurred cost
  experience simulator. *Annals of Actuarial Science* 17(1), 7-35.
  <https://doi.org/10.1017/S1748499522000057>
- **SynthETIC** (Benjamin Avanzi, Greg Taylor, Melantha Wang, Bernard Wong; R package also William
  Ho, with Patrick Laub). Avanzi, B., Taylor, G., Wang, M., Wong, B. (2021). SynthETIC: An
  individual insurance claim simulator with feature control. *Insurance: Mathematics and Economics*
  100, 296-308. <https://doi.org/10.1016/j.insmatheco.2021.06.004>

## Versions and rounding

- **Every data set was simulated with SPLICE 1.1.2 and SynthETIC 1.1.2**, in R 4.5.3 with
  data.table 1.18.6.1; each zip's `metadata.json` records them. Other versions may simulate
  different data from the same seed, so use these to reproduce a data set exactly. SynthETIC 1.1.1
  and earlier cannot reproduce covariates from a seed at all.
- **The CSVs are rounded**: money to the cent, every other number to 6 decimal places. They differ
  from SPLICE's own output by less than a cent, and totals that are exact in SPLICE can be a few
  cents out. The helpers add money in whole cents, so R, pandas and polars agree exactly, and
  compute incurred as paid to date plus case estimate, which can differ from the CSV's `incurred`
  by a cent or two.

## First: the files hold the future

Each data set holds every claim's full history to settlement, including payments long after the
last accident quarter. That future is the hold-out: a model fitted to a whole file has seen the
answer. Split the data at a valuation date, train only on what was known then, and score against
what happened after it. The helpers below do each step.

## Quick start

Each data set is one zip in the [v0.1 release](https://github.com/MLRWP/mlrwp-splice/releases/tag/v0.1),
holding `claims.csv`, `payments.csv` and `incurred.csv` (SPLICE's three tables, with SPLICE's
column names) and `metadata.json`. You can download a zip yourself and read the CSVs with any
tool (check it against the release's `checksums.txt`), or let the helpers do it: they download a
zip by its id, check it and cache it, and `read_splice(id, source = "folder")` reads one you
downloaded. Copy the helper file for your language into your project:

**R** ([`R/reserving_functions.R`](R/reserving_functions.R); needs data.table and digest)

```r
library(data.table)
source("reserving_functions.R")
data = read_splice("c5_s42_n200_inf0_cov3")
cut = cut_at_valuation(data, valuation = 40)            # training data: what is known at the end of quarter 40
snapshot = build_quarterly_snapshot(data)               # one row per claim per quarter to settlement, future included
paid = build_triangle(data, valuation = 40, type = "paid")
actual = actual_outstanding(data, valuation = 40)      # hold-out: what was actually paid after quarter 40
```

**pandas** ([`python/splice_pandas.py`](python/splice_pandas.py); needs pandas and numpy)

```python
import splice_pandas as sp
data = sp.read_splice("c5_s42_n200_inf0_cov3")
cut = sp.cut_at_valuation(data, valuation=40)
snapshot = sp.build_quarterly_snapshot(data)
actual = sp.actual_outstanding(data, valuation=40)
```

**polars** ([`python/splice_polars.py`](python/splice_polars.py); needs polars and numpy)

```python
import splice_polars as sl
data = sl.read_splice("c5_s42_n200_inf0_cov3")
cut = sl.cut_at_valuation(data, valuation=40)
snapshot = sl.build_quarterly_snapshot(data)
actual = sl.actual_outstanding(data, valuation=40)
```

The files hold every claim's future, which is the hold-out: train only on what was known at the
valuation (the cut, or the snapshot's rows up to it without its five future columns), and score
against what came after. The three give identical results; [`checks_helpers.R`](checks_helpers.R)
requires it. Versions are
in [`python/requirements.txt`](python/requirements.txt).

## The data sets

All have 40 accident quarters. Unless stated they have 1,500 claims a quarter on average, no
covariates, and no economic inflation (SPLICE's superimposed inflation is kept). Complexity 1 is
chain-ladder conforming; complexity 5 is the most irregular. The full list with counts is in
[`catalogue.csv`](catalogue.csv) and on the [website](https://mlrwp.github.io/mlrwp-splice/catalogue.html).

| Group | Data set | Description | Zip MB |
|---|---|---|---|
| A | [`c1_s42_n1500_inf0_cov0`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c1_s42_n1500_inf0_cov0.zip) | Core: complexity 1, chain-ladder conforming | 21.9 |
| A | [`c2_s42_n1500_inf0_cov0`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c2_s42_n1500_inf0_cov0.zip) | Core: complexity 2, notification delay depends on claim size | 21.9 |
| A | [`c3_s42_n1500_inf0_cov0`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c3_s42_n1500_inf0_cov0.zip) | Core: complexity 3, claims settle faster in later accident quarters | 21.9 |
| A | [`c4_s42_n1500_inf0_cov0`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c4_s42_n1500_inf0_cov0.zip) | Core: complexity 4, superimposed inflation of 10% a year on payments after quarter 30 | 22.4 |
| A | [`c5_s42_n1500_inf0_cov0`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s42_n1500_inf0_cov0.zip) | Core: complexity 5, irregular: size-dependent delays that drift over time, superimposed inflation on smaller claims | 22.0 |
| B | [`c1_s42_n1500_inf0_cov3`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c1_s42_n1500_inf0_cov3.zip) | Three covariates: complexity 1 | 20.6 |
| B | [`c2_s42_n1500_inf0_cov3`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c2_s42_n1500_inf0_cov3.zip) | Three covariates: complexity 2 | 20.6 |
| B | [`c3_s42_n1500_inf0_cov3`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c3_s42_n1500_inf0_cov3.zip) | Three covariates: complexity 3 | 20.6 |
| B | [`c4_s42_n1500_inf0_cov3`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c4_s42_n1500_inf0_cov3.zip) | Three covariates: complexity 4 | 21.0 |
| B | [`c5_s42_n1500_inf0_cov3`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s42_n1500_inf0_cov3.zip) | Three covariates: complexity 5 (also seed 42 of group E) | 20.8 |
| C | [`c1_s42_n1500_inf0_cov1`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c1_s42_n1500_inf0_cov1.zip) | One covariate, injury severity: complexity 1 | 20.7 |
| C | [`c5_s42_n1500_inf0_cov1`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s42_n1500_inf0_cov1.zip) | One covariate, injury severity: complexity 5 | 20.9 |
| D | [`c1_s42_n200_inf0_cov3`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c1_s42_n200_inf0_cov3.zip) | Small, three covariates: complexity 1 | 2.8 |
| D | [`c5_s42_n200_inf0_cov3`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s42_n200_inf0_cov3.zip) | Small, three covariates: complexity 5 | 2.8 |
| E | [`c5_s43_n1500_inf0_cov3`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s43_n1500_inf0_cov3.zip) | Seeds: complexity 5, three covariates, seed 43 | 20.7 |
| E | [`c5_s44_n1500_inf0_cov3`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s44_n1500_inf0_cov3.zip) | Seeds: complexity 5, three covariates, seed 44 | 20.8 |
| E | [`c5_s45_n1500_inf0_cov3`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s45_n1500_inf0_cov3.zip) | Seeds: complexity 5, three covariates, seed 45 | 20.9 |
| E | [`c5_s46_n1500_inf0_cov3`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s46_n1500_inf0_cov3.zip) | Seeds: complexity 5, three covariates, seed 46 | 20.8 |
| F | [`c5_s42_n1500_inf1_cov0`](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s42_n1500_inf1_cov0.zip) | Inflation: complexity 5 with SPLICE's own economic inflation, 2% a year | 22.3 |

Start with `c5_s42_n200_inf0_cov3` to try your code, then group A.

## SPLICE data sets used on the MLRWP blog

Posts on the [MLRWP blog](https://institute-and-faculty-of-actuaries.github.io/mlr-blog/) use other
SPLICE data sets, made by others and kept where they made them. They are linked here, not copied:
none is part of this repository or its releases, and the helpers do not read them. The
[website](https://mlrwp.github.io/mlrwp-splice/catalogue.html#splice-data-sets-used-on-the-mlrwp-blog)
lists the posts that use each.

| Data set | Made by | Complexity | Claims a quarter | Quarters | Seed | Files |
|---|---|--:|--:|--:|--:|---|
| SPLICE example 1 | SPLICE's authors | 1 | 90 | 40 | 42 | [`complexity_1/`](https://github.com/agi-lab/SPLICE/tree/main/datasets/complexity_1) |
| SPLICE example 2 | SPLICE's authors | 2 | 90 | 40 | 42 | [`complexity_2/`](https://github.com/agi-lab/SPLICE/tree/main/datasets/complexity_2) |
| SPLICE example 3 | SPLICE's authors | 3 | 90 | 40 | 42 | [`complexity_3/`](https://github.com/agi-lab/SPLICE/tree/main/datasets/complexity_3) |
| SPLICE example 4 | SPLICE's authors | 4 | 90 | 40 | 42 | [`complexity_4/`](https://github.com/agi-lab/SPLICE/tree/main/datasets/complexity_4) |
| SPLICE example 5 | SPLICE's authors | 5 | 90 | 40 | 42 | [`complexity_5/`](https://github.com/agi-lab/SPLICE/tree/main/datasets/complexity_5) |
| ML in reserving journey | Adam Stanley | 2 | 2,000 | 30 | 42 | [`_sim_data.RDS`](https://institute-and-faculty-of-actuaries.github.io/mlr-blog/post/foundations/ml-journey/_sim_data.RDS) |

- **SPLICE examples 1 to 5** are the example data sets of SPLICE's authors, Benjamin Avanzi, Greg
  Taylor and Melantha Wang, in the [`datasets`](https://github.com/agi-lab/SPLICE/tree/main/datasets)
  folder of [agi-lab/SPLICE](https://github.com/agi-lab/SPLICE) (GPL-3), made by its
  `generate_datasets.R`. Each folder also holds the same scenario with SynthETIC's example
  covariates (`*_cov.csv`). To cite them, the authors ask for `citation("SPLICE")`: Avanzi, B.,
  Taylor, G. and Wang, M. (2023), SPLICE: a synthetic paid loss and incurred cost experience
  simulator, *Annals of Actuarial Science* 17(1), 7-35,
  <https://doi.org/10.1017/S1748499522000057>.
- **ML in reserving journey** was made by Adam Stanley with SPLICE's `generate_data()` for the post
  [My Machine Learning in Reserving
  Journey](https://institute-and-faculty-of-actuaries.github.io/mlr-blog/post/foundations/ml-journey/)
  (2023), and is kept on the MLRWP blog as the R list `generate_data()` returns (read it with
  `readRDS()`). Credit the post and SPLICE when you use it.

## Simulating your own

```sh
Rscript simulate.R complexity=5 seed=42 claims=1500 inflation=0 covariates=3   # one data set, into data/
Rscript build_catalogue.R                                                      # every set in catalogue.csv
```

Needs R with data.table, SPLICE 1.1.2, SynthETIC 1.1.2 or later, digest, jsonlite and here. The
simulation (`simulate_splice()` in [`R/splice_functions.R`](R/splice_functions.R)) follows SPLICE's
`generate_data()`, and adds what it cannot do: switch economic inflation off while keeping
superimposed inflation, and use a single covariate. Each zip's `metadata.json` holds a SHA-256 of
each CSV, so you can check a re-simulation against the published data. See the website's
"Simulating your own" and "Traps" pages.

## Using it with an AI assistant

[`skills/mlrwp-splice/SKILL.md`](skills/mlrwp-splice/SKILL.md) is an
[Agent Skill](https://agentskills.io/specification): instructions an assistant (Claude Code, the
Claude apps, and other tools that read the format) loads when a task involves these data sets, so
it cuts at a valuation date, uses the helpers and avoids the traps. Install it by copying the folder
into the assistant's skills folder (for Claude Code, `~/.claude/skills/`), or upload
`mlrwp-splice.zip` from the release to the Claude apps. See the website's "Using this with an AI
assistant" page. For agents working on the repository itself, see [`AGENTS.md`](AGENTS.md).

## Licences

- **Code** (`R/`, `python/`, the scripts): GNU GPL version 3, in [`LICENSE`](LICENSE), as SPLICE
  and SynthETIC are.
- **Data and documentation** (the zips, `catalogue.csv`, the website's text, the skill): CC BY 4.0, in
  [`LICENSE-data`](LICENSE-data).

Copyright (c) 2026 Machine Learning in Reserving Working Party.

## Citing

Cite the SPLICE and SynthETIC papers above, and this repository with the release you used:

> McGuire, G. (2026). *mlrwp-splice: SPLICE claims data sets for reserving
> research*, release v0.1. Machine Learning in Reserving Working Party.
> <https://github.com/MLRWP/mlrwp-splice>

[`CITATION.cff`](CITATION.cff) has the same in machine-readable form. What changed in each release
is in [`CHANGELOG.md`](CHANGELOG.md).

The repository and its website were built by Grainne McGuire with the assistance of Claude Code
(Anthropic) running Claude Opus 5.5.
