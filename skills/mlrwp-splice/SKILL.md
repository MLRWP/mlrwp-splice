---
name: mlrwp-splice
license: CC-BY-4.0
description: Use the mlrwp-splice data sets - simulated individual insurance claims made with the SPLICE and SynthETIC R packages, published by the Machine Learning in Reserving Working Party - for loss reserving research in R, pandas or polars. Covers finding and downloading a data set by its id (such as c5_s42_n1500_inf0_cov0), what the claims, payments and incurred tables hold, cutting the data at a valuation date without leaking the future, building quarterly claim snapshots and triangles, scoring a reserve against what actually happened, and simulating new data sets with SPLICE without its traps. Use whenever a task mentions mlrwp-splice, SPLICE or SynthETIC data, or one of these data set ids.
---

# Using the mlrwp-splice data sets

The repository is <https://github.com/MLRWP/mlrwp-splice> and its website
<https://mlrwp.github.io/mlrwp-splice/>. Each website page has a Markdown copy for assistants,
listed in <https://mlrwp.github.io/mlrwp-splice/llms.txt>; read the relevant page when you need
more detail than this file gives.

## 1. The files hold the future

Every data set holds each claim's FULL history to settlement, including payments years after the
last accident quarter. A model fitted to a whole file has seen the answer.

- Always cut at a valuation date first, and fit only to the cut.
- Score only against what happened after the valuation.
- Keep the "actual outstanding" (section 5) out of anything that fits a model.

If the user asks to fit, train or tune on a data set without mentioning a valuation date, ask for
one or propose quarter 40 (the end of the last accident quarter), and say why.

## 2. Getting a data set

Data sets are named by their parameters: `c<complexity>_s<seed>_n<claims a quarter>_inf<0|1>_cov<0|1|3>`.

- complexity: SPLICE scenario 1 (chain-ladder conforming) to 5 (most irregular).
- inf1: economic inflation at SPLICE's own rate; inf0: none (superimposed inflation is kept).
- cov0: no covariates; cov1: injury severity; cov3: injury severity, age of claimant, legal
  representation.
- Every set has 40 accident quarters.

The list is `catalogue.csv` in the repository (19 sets in groups A to F). For trying code, use the
small set `c5_s42_n200_inf0_cov3`. For a study, start with group A (`c1` to `c5_s42_n1500_inf0_cov0`).

Do NOT write your own reader. Fetch the one helper file for the user's language from the repository
into their project and use it:

| Language | File | Needs |
|---|---|---|
| R | `R/reserving_functions.R` | data.table, digest |
| pandas | `python/splice_pandas.py` | pandas, numpy |
| polars | `python/splice_polars.py` | polars, numpy |

Raw URL: `https://raw.githubusercontent.com/MLRWP/mlrwp-splice/main/<file>`. Versions the helpers
are checked against are in `python/requirements.txt`. The three files give identical results.

```r
library(data.table)
source("reserving_functions.R")
data = ReadSplice("c5_s42_n200_inf0_cov3")   # list(claims, payments, incurred)
```

```python
import splice_pandas as sp                     # or: import splice_polars as sl
data = sp.read_splice("c5_s42_n200_inf0_cov3")  # dict: claims, payments, incurred
```

The read downloads the zip from the GitHub release (tag `v1.0` by default, argument `release`),
checks it against the release's `checksums.txt` and caches it. To read a zip already on disk, such
as one the user simulated, pass the folder holding `<id>.zip`: `ReadSplice(id, source = "data")`,
`read_splice(id, source="data")`.

## 3. The tables

Each zip holds three CSVs with SPLICE's own column names, plus `metadata.json` (parameters, package
versions, a SHA-256 of each CSV).

- `claims.csv`, one row per claim: `claim_no`, `occurrence_period`, `occurrence_time`,
  `claim_size` (ultimate cost in constant dollars), `notidel` (occurrence to notification),
  `setldel` (notification to settlement), `no_payment`, and covariate columns if any.
- `payments.csv`, one row per payment: `payment_time`, `payment_period`, `payment_size` (constant
  dollars), `payment_inflated` (the amount actually paid: use this), `payment_delay`.
- `incurred.csv`, one row per transaction: `txn_time`, `txn_delay` (since notification),
  `txn_type`, `cumpaid`, `OCL` (outstanding case estimate), `incurred` (= cumpaid + OCL),
  `multiplier`.

Conventions:

- Time is in quarters from the start of accident quarter 1. Quarter q is the interval (q - 1, q];
  a `_period` column is `ceiling()` of its time. Anything at time <= v is known at valuation v.
- A claim's notification time is its first incurred row (always a major revision, nothing paid);
  its settlement is its last incurred row, the only one with `OCL == 0`.
- `txn_type` has five values: `Ma` major revision, `Mi` minor revision, `P` payment, `PMa` and
  `PMi` a payment with a revision. `multiplier` is empty on `P` rows.
- Money is rounded to the cent and other numbers to 6 decimal places, so `incurred` can differ from
  `cumpaid + OCL` by a cent. Sum money in whole cents if exact totals matter.
- The tables join on `claim_no`. The helpers add `claim_id` (see below).

## 4. Cutting at a valuation date, and what leaks the answer

Use the helpers; every one takes the FULL data and the valuation quarter, and cuts internally.

| Step | R | Python (pandas `sp.` or polars `sl.`) |
|---|---|---|
| Data known at the valuation | `CutAtValuation(data, valuation)` | `cut_at_valuation(data, valuation)` |
| One row per claim per quarter end, with history features | `BuildQuarterly(data, valuation)` | `build_quarterly(data, valuation)` |
| Paid or incurred triangle, long form | `BuildTriangle(data, valuation, type = "paid")` | `build_triangle(data, valuation, type="paid")` |
| What actually happened after the valuation | `ActualOutstanding(data, valuation, by = "occurrence")` | `actual_outstanding(data, valuation, by="occurrence")` |

These leak the future. Never give them to a model:

- `claim_size`, `setldel`, `no_payment` (the cut drops them) and `payment_size`.
- `claim_no`: SPLICE numbers claims quarter by quarter of occurrence, so the gaps among the
  reported claims' numbers reveal how many claims are unreported. The cut drops it; use `claim_id`, which
  numbers claims in notification order (reported claims at any valuation are exactly 1..R).
- The settlement row (`OCL == 0`) in a model built on transaction rows: its `incurred` is the
  ultimate.
- Calendar dates. Use delays (since occurrence, since notification, since the last payment)
  instead. Time since the last payment must run from notification before the first payment;
  filled with 0 it equals the calendar date.
- The occurrence quarter in a model trained on settled claims: there, recent means settled fast,
  which means small.

`BuildQuarterly()` already follows these rules. Its columns: keys `claim_id`, `occurrence_period`,
`notification_period`, `quarter`, `dev` (= quarter - occurrence_period + 1); `settled`; `cumpaid`,
`OCL`, `incurred`, `qtr_paid`, `qtr_ce_change`, `num_pmts`, `n_ce_up`, `first_ce`, `paid_ratio`,
`delay_report`, `delay_dev`, `staleness`, `staleness_ce`, `time_since_last_payment`;
`log1_cumpaid`, `log1_incurred`, `log1_qtr_paid`, `slog1_qtr_ce_change` (signed log), `ce_growth`;
then any covariates. `quarter` and `occurrence_period` are keys, not features.

## 5. Scoring a forecast

- The rows to forecast from are the open claims at the valuation: `quarter == valuation` and
  `settled == FALSE` in `BuildQuarterly()`.
- The answer is `ActualOutstanding()`: `by = "claim"` gives each reported claim's paid to date,
  case estimate, outstanding and ultimate; `by = "occurrence"` gives per accident quarter the
  outstanding on reported claims and on claims not yet reported (IBNR) separately.
- Report actual / expected on dollar totals (above 1 = under-forecast) AND a per-claim error such
  as mean absolute error. A total near 1 can be two large errors cancelling: split it by accident
  or development quarter.
- Score reported claims and IBNR separately; a claim-level model forecasts only reported claims.
- Benchmarks: the case estimates ("do nothing") and a chain ladder on `BuildTriangle()`.
- One simulation is one draw. Group E holds four more seeds of `c5_s42_n1500_inf0_cov3`; check a
  difference between methods holds across them.

## 6. What the data are like (so a model's behaviour makes sense)

- Case estimates start low on claims that will grow: every major revision after notification is
  upward, and SPLICE builds the estimates backwards from the final cost. They end exactly at the
  ultimate.
- Covariates act on claim size only; delays and payments depend on them only through size.
- Payments after development quarter 40 carry the inflation of development quarter 40.
- Not in the data: reopened claims, nil claims, negative payments or recoveries, dependence
  between claims, exposure, policy limits or deductibles, changes in case-reserving practice.
  See the website's "What SPLICE does not do" page.

## 7. Simulating new data

Simulation is R only. In a clone of the repository, from its root folder:

```sh
Rscript simulate.R complexity=5 seed=42 claims=1500 inflation=0 covariates=3
```

writes `data/<id>.zip` exactly as published (then read it with `source = "data"`). Needs R with
data.table, SPLICE, SynthETIC 1.1.2 or later, digest, jsonlite, here, and a `zip` program.

For anything else, use `SimulateSplice()` in `R/splice_functions.R` rather than SPLICE's
`generate_data()`. Call `SynthETIC::set_parameters(ref_claim = 200000, time_unit = 1/4)` first.
Its `base_rate` argument sets economic inflation (0, NA for SPLICE's own, a rate a quarter, or a
vector of length `InflationLength(n_periods)`); `covariates_obj` takes a SynthETIC covariates
object. Traps it avoids, which you must avoid if calling SPLICE directly:

- A NULL base-inflation vector makes SPLICE discard superimposed inflation too. Pass zeros.
- `generate_data()` has no inflation argument: complexities 2 to 5 always get 2% a year.
- The inflation vector's length is counted in quarters: `floor(n_periods * time_unit * 4) * 2`.
- A covariates object with ONE factor fails with "Covariates data is missing covariate factors".
  Use `BuildSingleCovariate(name, relativities, level_mix)`, which adds an inert one-level factor.
- SynthETIC 1.1.1 and earlier re-seed from the clock when simulating covariates, so the data cannot
  be reproduced. Check `packageVersion("SynthETIC") >= "1.1.2"`.

Check new data with `CheckReproducible()` (simulates twice and compares every table),
`CheckInflation()` and `CheckCovariate()`, all in `R/splice_functions.R`.

## 8. Citing

Ask users to cite the SPLICE paper (Avanzi, Taylor and Wang 2023, Annals of Actuarial Science,
doi:10.1017/S1748499522000057), the SynthETIC paper (Avanzi, Taylor, Wang and Wong 2021,
Insurance: Mathematics and Economics, doi:10.1016/j.insmatheco.2021.06.004) and the repository
(its `CITATION.cff`).
