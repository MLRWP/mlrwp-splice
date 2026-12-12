# Traps

Things that have gone wrong, silently or with a misleading message, in simulating SPLICE data and in using it. The repository’s code avoids all of them; they matter if you call SPLICE yourself or write your own helpers.

## Using the data

### The files hold the future

Every claim’s full history to settlement is in the files: that is the hold-out a forecast is scored against. Fitting to a whole file, or to any table not cut at the valuation, uses information no one has at the valuation date. Build training data with `cut_at_valuation()`, or from the quarterly snapshot’s rows up to the valuation without its five future columns (`settlement_time`, `settlement_period`, `setldel`, `ultimate`, `claim_size_uninflated`). Keep those columns and the actual outstanding (`actual_outstanding()`) out of anything that fits a model.

### Claim numbers give away the unreported claims

SPLICE numbers claims quarter by quarter of occurrence. Among the claims reported by a valuation, the gaps in `claim_no` are claims that have occurred and not yet been reported: in `c5_s42_n200_inf0_cov3` at quarter 40 there are 404 gaps below the largest reported number, of 407 claims unreported. Any model or feature that sees `claim_no` can count the IBNR. The cut drops it and numbers claims by `claim_id`, in order of notification.

### Columns that know the ending

`claim_size`, `setldel` and `no_payment` are each a claim’s future: its ultimate cost in constant dollars, when it will settle, and how many payments it will have. So, at the transaction level, is the settlement row, the claim’s last incurred row, where `OCL` is zero and `incurred` is the ultimate. A model fitted to transaction rows must drop it.

### Dates in disguise

Give a model delays (since occurrence, since notification, since the last payment), not dates. Two ways a date slips back in:

- **Time since the last payment, filled with zero before the first payment**, equals the calendar date on every claim not yet paid. Start the clock at notification instead (the quarterly snapshot does).
- **The occurrence quarter in a model trained on settled claims.** Among the training claims, a recent occurrence quarter means the claim settled fast, which mostly means it was small; the model applies that to the recent claims still open, which are not.

### Payments after development quarter 40 are inflated as at quarter 40

SynthETIC’s inflation step treats any payment made after development quarter 40 (after time *i* + 39 for occurrence quarter *i*) as if it were made at the end of development quarter 40: the payment keeps its true date in `payment_time`, but its inflation, base and superimposed, stops there. In group A that affects between 4 and 1,060 payments a data set, 1.55% of the dollars at most (on complexity 5). It matters only to someone modelling inflation on the tail: the late payments carry less inflation than their dates imply.

### Rounding

The CSVs are rounded to the cent and 6 decimal places, so `incurred` can differ from `cumpaid + OCL` by a cent and sums that are exact in SPLICE can be a few cents out. The helpers sum in whole cents.

### Dividing money in polars

polars divides a column by a constant by multiplying by its reciprocal, which is not always the same as dividing. to_cents to dollars:

``` python
import numpy as np
import polars as pl
cents = np.random.default_rng(1).integers(0, 10**10, 100_000)
by_polars = pl.DataFrame({"cents": cents}).select(pl.col("cents") / 100)["cents"].to_numpy()
by_numpy = cents / 100
print((by_polars != by_numpy).sum(), "of", len(cents), "differ, for example",
      repr(by_polars[by_polars != by_numpy][0]), "against", repr(by_numpy[by_polars != by_numpy][0]))
```

    13272 of 100000 differ, for example np.float64(94864944.71000001) against np.float64(94864944.71)

The difference is in the last digit, harmless in a model but enough to stop two implementations agreeing exactly. `splice_polars.py` converts through numpy (`_dollars()`) so that R, pandas and polars give identical results.

## Simulating with SPLICE

### A NULL inflation vector also throws away superimposed inflation

To switch economic inflation off, the natural thing is to pass `base_inflation_vector = NULL`. Inside SPLICE’s `claim_history()` that does more:

``` r
if (is.null(base_inflation_vector)) {
    base_inflation_vector <- rep(0, times = max_quarters)
    inflated <- FALSE
}
```

`inflated = FALSE` builds the case estimates from the uninflated payments, discarding superimposed inflation as well. Pass a vector of zeros. Nor can economic inflation be divided out afterwards: it is folded into each revision of the case estimate.

### generate_data() has no inflation argument

SPLICE’s `generate_data()` always uses the complexity’s own economic inflation, 2% a year on complexities 2 to 5, so it cannot simulate them without it. `simulate_splice()` takes a `base_rate` argument instead; every data set here except group F was simulated with it set to 0.

### The inflation vector is counted in quarters

Its length is `floor(n_periods * time_unit * 4) * 2` (twice the number of quarters in the occurrence periods), not the number of periods. On quarterly periods that is `2 * n_periods`; on annual periods, `8 * n_periods`. `inflation_length()` gives it. A wrong length stops with an error rather than giving wrong data.

### One covariate fails with a misleading error

A SynthETIC covariates object with a single factor fails with

    Covariates data is missing covariate factors.

although the data has its factor: with one factor, the table of level combinations collapses to a vector and loses the factor’s name. Add a second factor with a single level, which every claim takes and so changes nothing. `build_single_covariate()` adds one, named `dummy`, and `attach_covariates()` drops it again.

### The seed was discarded with covariates (SynthETIC 1.1.1 and earlier)

Up to SynthETIC 1.1.1, simulating covariates re-seeded the random number generator from the clock, so any simulation with covariates was irreproducible: two runs with the same seed gave different data, with no warning. SynthETIC 1.1.2 (August 2026) fixed it; this site was built with 1.1.2. Check `packageVersion("SynthETIC")` before relying on a seed with covariates; `simulate_splice()` refuses covariates under an older version. `check_reproducible()` runs a simulation twice and compares every table, and is the only check that catches this kind of failure.

### “More than 3% of the payments were outside the bound”

SynthETIC warns when payments fall beyond the last development period of its own summaries. On a short simulation that is routine and harmless; on 40 quarters it suggests the delays are too long for the window. None of the data sets here gave it (0 warnings across all of them, as recorded in each `metadata.json`).

### Smaller things

- SPLICE’s parameter list spells superimposed inflation by payment time `si_payment_funtion`. Keep the typo when passing it on.
- `set_parameters(ref_claim = 200000, time_unit = 1/4)` must be called before any simulation: the modules read these from a package environment, not from their arguments.
- `incurred.csv`’s `txn_type` has five values, not three: payments and revisions often coincide (`PMa`, `PMi`).

## Session information

``` r
sessionInfo()
```

    R version 4.5.3 (2026-03-11)
    Platform: aarch64-apple-darwin20
    Running under: macOS 27.2.1

    Matrix products: default
    BLAS:   /Library/Frameworks/R.framework/Versions/4.5-arm64/Resources/lib/libRblas.0.dylib 
    LAPACK: /Library/Frameworks/R.framework/Versions/4.5-arm64/Resources/lib/libRlapack.dylib;  LAPACK version 3.12.1

    locale:
    [1] en_US.UTF-8/en_US.UTF-8/en_US.UTF-8/C/en_US.UTF-8/en_US.UTF-8

    time zone: Europe/Dublin
    tzcode source: internal

    attached base packages:
    [1] stats     graphics  grDevices utils     datasets  methods   base     

    other attached packages:
    [1] plotly_4.12.1       ggplot2_4.0.4       data.table_1.18.6.1

    loaded via a namespace (and not attached):
     [1] Matrix_1.7-4       gtable_0.3.6       jsonlite_2.0.0     dplyr_1.2.1       
     [5] compiler_4.5.3     Rcpp_1.1.2         tidyselect_1.2.1   tidyr_1.3.2       
     [9] png_0.1-9          scales_1.4.0       yaml_2.3.12        fastmap_1.2.0     
    [13] here_1.0.2         lattice_0.22-9     reticulate_1.47.0  R6_2.6.1          
    [17] generics_0.1.4     knitr_1.52         htmlwidgets_1.6.4  tibble_3.3.1      
    [21] rprojroot_2.1.1    pillar_1.11.1      RColorBrewer_1.1-3 rlang_1.3.0       
    [25] xfun_0.62          S7_0.2.2           otel_0.3.0         viridisLite_0.4.3 
    [29] cli_3.6.6          withr_3.0.3        magrittr_2.0.5     digest_0.6.39     
    [33] grid_4.5.3         lifecycle_1.0.5    vctrs_0.7.3        evaluate_1.0.5    
    [37] glue_1.8.1         farver_2.1.2       rmarkdown_2.32     purrr_1.2.2       
    [41] httr_1.4.9         tools_4.5.3        pkgconfig_2.0.3    htmltools_0.5.9   

``` python
import sys, numpy, pandas, polars
print(sys.version)
```

    3.12.13 (main, Mar 25 2026, 03:16:06) [Clang 22.1.1 ]

``` python
print("numpy", numpy.__version__, "| pandas", pandas.__version__, "| polars", polars.__version__)
```

    numpy 2.5.5 | pandas 3.1.2 | polars 2.2.0
