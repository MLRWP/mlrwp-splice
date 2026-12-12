# The five complexities

SPLICE comes with five preset scenarios, numbered by how hard they make reserving: complexity 1 is built to suit the chain ladder, and complexity 5, in the SPLICE paper’s words, “is in complete breach of chain ladder assumptions”. Every data set here is one of the five.

## What changes between them

Only the delays and the inflation change. Everything else (claim counts, claim sizes, the number and constant-dollar sizes of payments, and the rules for case estimates) is the same. The table gives SPLICE’s settings at a reference claim of 200,000, in quarters.

|  | Notification delay (mean) | Settlement delay (mean) | Superimposed inflation | Economic inflation in SPLICE |
|----|----|----|----|----|
| 1 | 1 quarter for every claim | rises with size: 6 + 4 log(size / 20,000), within \[1, 25\]; cv 0.3 | none | none |
| 2 | falls with size, from 3 quarters to 1 | as 1 | none | 2% a year |
| 3 | as 2 | as 1, times 1 - 0.0015 \* occurrence quarter: claims settle steadily faster | none | 2% a year |
| 4 | as 2 | as 1 | 10% a year on every payment after time 30 | 2% a year |
| 5 | as 2 | as 1, but cv 0.6, faster for later occurrence quarters, and from quarter 21 small claims (under 20,000) much faster | by payment time, up to 30% a year for the smallest claims, none at 200,000 and above; claims under 50,000 occurring after quarter 20 cut by up to 40% | 2% a year |

Two notes on the table:

- **Economic inflation is off in every data set here except group F**, which has SPLICE’s own 2% a year on complexity 5. Superimposed inflation is kept everywhere: it is part of what makes a complexity hard.
- Complexity 5’s occurrence effect is SynthETIC’s “legislative change”: from occurrence quarter 21, small claims are smaller and settle faster.

## The same claims in every complexity

At the same seed, the five complexities simulate **the same claims**: in group A, all five have the same 60,076 claims with the same occurrence times and sizes, and the same 315,929 payments in constant dollars. Only the delays and the inflation differ, where the table above says they do, and with them the payment dates and the case estimates. (Where two complexities share a delay setting they share the delays too: complexities 1, 2 and 4 have identical settlement delays, and complexities 2 to 5 identical notification delays.) So a difference in results between complexities is a difference of timing and inflation, not of the claims.

The covariate sets are paired differently. Group B’s complexity 5 has the same claim count, occurrence times and total claim size as group A’s, but the covariates rescale each claim’s size, so every later draw differs: B is not A with columns added.

## The chain ladder on each

A sanity number for each complexity: a paid chain ladder, fitted to the 40 x 40 quarterly triangle at quarter 40 with volume-weighted factors, against what was actually paid.

The chain ladder

``` r
# Volume-weighted chain ladder on a cumulative paid triangle from build_triangle(); returns the
# forecast incremental paid in each future cell up to development quarter v.
chain_ladder = function(tri, v) {
  square = CJ(occurrence_period = seq_len(v), dev = seq_len(v))
  tri = merge(square, tri[, .(occurrence_period, dev, cumulative)], all.x = TRUE)
  setorder(tri, dev, occurrence_period)
  for (j in seq_len(v - 1)) {
    rows = tri[dev == j & occurrence_period + j <= v, occurrence_period]
    f = tri[dev == j + 1 & occurrence_period %in% rows, sum(cumulative)] /
      tri[dev == j & occurrence_period %in% rows, sum(cumulative)]
    prev = tri[dev == j, cumulative]
    tri[dev == j + 1 & is.na(cumulative), cumulative := prev[occurrence_period] * f]
  }
  setorder(tri, occurrence_period, dev)
  tri[, incremental := cumulative - shift(cumulative, fill = 0), by = occurrence_period]
  tri[occurrence_period + dev - 1 > v, .(occurrence_period, dev, forecast = incremental)]
}

v = 40
results = rbindlist(lapply(1:5, function(k) {
  d = a[[k]]
  forecast = chain_ladder(build_triangle(d, v, "paid"), v)
  # What was actually paid in the same cells: the triangle at quarter 80 holds every cell up to
  # development quarter 40 for occurrence quarters 1-40
  actual = build_triangle(d, 2 * v, "paid")[occurrence_period <= v & dev <= v & occurrence_period + dev - 1 > v]
  cells = merge(forecast, actual[, .(occurrence_period, dev, actual = incremental)], by = c("occurrence_period", "dev"))
  stopifnot(nrow(cells) == nrow(forecast))
  cells[, complexity := k]
}))
outstanding = sapply(a, function(d) sum(actual_outstanding(d, v)$outstanding))
summary = results[, .(forecast = sum(forecast), actual = sum(actual)), by = complexity]
summary[, ratio := forecast / actual]
summary[, tail := outstanding[complexity] - actual]
```

A chain ladder on a 40 x 40 triangle forecasts only to development quarter 40, so it is scored against the payments actually made in those cells, quarters 41 to 79. Payments after development quarter 40 are left out of both; they are small except on complexity 5, where they are 3.9% of the outstanding.

| complexity | forecast (\$m) | actual (\$m) | forecast / actual | paid after development quarter 40 (\$m) |
|---:|---:|---:|---:|---:|
| 1 | 4,155.9 | 4,043.1 | 1.028 | 2.6 |
| 2 | 4,530.2 | 4,185.5 | 1.082 | 2.7 |
| 3 | 4,685.2 | 4,072.3 | 1.151 | 1.7 |
| 4 | 5,922.2 | 6,784.8 | 0.873 | 7.7 |
| 5 | 7,756.9 | 5,917.3 | 1.311 | 239.6 |

On complexity 1, built for it, the chain ladder is close (1.028). It over-forecasts complexities 2, 3 and 5 (1.082, 1.151, 1.311) and under-forecasts complexity 4 (0.873), whose 10% superimposed inflation starts at time 30 and so is mostly in the future, where the chain ladder’s past factors cannot see it.

By period (choose the complexity from the menu; black is actual, grey dotted the chain ladder):

The calendar panel shows where each complexity goes wrong. On complexity 4 the actual payments are above the forecast in 32 of the 39 future calendar quarters, as the superimposed inflation compounds. On complexity 5 the chain ladder’s over-forecast grows the further ahead it looks: claims from later accident quarters settle faster than the past development pattern says, so the late development it projects for them does not happen.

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
    [29] cli_3.6.6          withr_3.0.3        magrittr_2.0.5     crosstalk_1.2.2   
    [33] digest_0.6.39      grid_4.5.3         lifecycle_1.0.5    vctrs_0.7.3       
    [37] evaluate_1.0.5     glue_1.8.1         farver_2.1.2       rmarkdown_2.32    
    [41] purrr_1.2.2        httr_1.4.9         tools_4.5.3        pkgconfig_2.0.3   
    [45] htmltools_0.5.9   
