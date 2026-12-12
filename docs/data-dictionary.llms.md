# Data dictionary

Each zip holds three CSV files, SPLICE’s three tables with SPLICE’s own column names, so SPLICE’s documentation applies to them, and a `metadata.json`.

## Time and money

- **Time is in quarters**, measured continuously from the start of the first occurrence quarter. Time 3.2 is a fifth of the way through quarter 4: **quarter *q* is the interval (*q* - 1, *q*\]**, and a `_period` column is the `ceiling()` of its time. Delays (`notidel`, `setldel`, `payment_delay`, `txn_delay`) are in quarters too.
- **Money is in dollars at a reference claim size of 200,000** (SynthETIC’s `ref_claim`), rounded to the cent. `payment_inflated` is the amount actually paid; `claim_size` and `payment_size` are in constant dollars, before inflation (base and superimposed). The case-estimate columns (`incurred`, `OCL`, `cumpaid`) are in paid (inflated) dollars.
- **Every data set was simulated with SPLICE 1.1.2 and SynthETIC 1.1.2** (each zip’s `metadata.json` below records the versions). Other versions may give different data from the same seed.
- **The CSVs are rounded**: money to the cent and every other number to 6 decimal places, which makes the zips about 40% smaller. So they differ from SPLICE’s own output by less than a cent, a loading of exactly 1 can read 0.9999999, and sums that are exact in SPLICE can be a few cents out (table below). The rounding moves no time across a quarter end.

## claims.csv: one row per claim

| Column | Type | Meaning |
|----|----|----|
| `claim_no` | integer | SPLICE’s claim number: claims are numbered quarter by quarter of occurrence. Joins the three tables. |
| `occurrence_period` | integer | Quarter of occurrence, 1 to 40. |
| `occurrence_time` | number | Time of occurrence. |
| `claim_size` | money | The claim’s total cost in constant dollars: the sum of its `payment_size`. |
| `notidel` | number | Notification delay: quarters from occurrence to notification. |
| `setldel` | number | Settlement delay: quarters from notification to settlement (the last payment). |
| `no_payment` | integer | Number of payments. |
| `legal_representation` | text | Groups B, D and E only: `Y` or `N`. |
| `injury_severity` | integer | Groups B to E: 1 to 6. |
| `age_of_claimant` | text | Groups B, D and E only: `0-15`, `15-30`, `30-50`, `50-65`, `over 65`. |

The three covariates are SynthETIC’s example covariates, used as they are; neither SynthETIC nor SPLICE says what the levels mean, so this site does not either. They act only on claim size, through size relativities (severity 0.6, 1.2, 2.5, 5, 8 and 0.4 for levels 1 to 6; legal representation 2.0; age 1.25 to 0.70 from youngest to oldest, with small interactions). Delays and payment patterns follow from the size, as for every claim. Legal representation `N` occurs only with severity 1.

## payments.csv: one row per payment

| Column | Type | Meaning |
|----|----|----|
| `claim_no`, `occurrence_period`, `occurrence_time`, `claim_size`, `notidel`, `setldel` |  | The claim’s values, repeated. |
| `pmt_no` | integer | Payment number within the claim, 1 to `no_payment`. |
| `payment_time` | number | Time of the payment. |
| `payment_period` | integer | Quarter of the payment, `ceiling(payment_time)`. |
| `payment_size` | money | The payment in constant dollars. |
| `payment_inflated` | money | The payment actually made, after inflation. **Use this for paid amounts.** |
| `payment_delay` | number | Quarters since the previous payment (for the first payment, since notification). |

## incurred.csv: one row per transaction

A transaction is a payment, a revision of the case estimate, or both at once. The rows trace the claim’s case estimate from notification to settlement.

| Column | Type | Meaning |
|----|----|----|
| `claim_no`, `claim_size` |  | The claim’s values, repeated. |
| `txn_time` | number | Time of the transaction. |
| `txn_delay` | number | Quarters since notification. |
| `txn_type` | text | `Ma` major revision, `Mi` minor revision, `P` payment, `PMa` payment with a major revision, `PMi` payment with a minor revision. |
| `cumpaid` | money | Paid to date, just after the transaction. |
| `OCL` | money | The outstanding case estimate just after the transaction. |
| `incurred` | money | `cumpaid + OCL`: the incurred estimate. |
| `multiplier` | number | The revision’s factor: on `incurred` for a major revision, on `OCL` for a minor one; empty for a payment alone. The notification row’s is 1. |

Every claim’s first row is its notification, a major revision (`Ma`) with nothing paid, and its last row its settlement, the only row with `OCL` zero. Combined rows are common: `PMi` is 30% of the rows in c5_s42_n200_inf0_cov3.

## How the tables fit together

Join on `claim_no`. These relationships hold in every data set, to the rounding; here is how far off they are in c5_s42_n200_inf0_cov3:

| relationship                                           | largest difference |
|:-------------------------------------------------------|-------------------:|
| sum of payment_size = claim_size                       |              4e-02 |
| sum of payment_delay = setldel                         |              3e-06 |
| first txn_time = occurrence_time + notidel             |              1e-06 |
| last txn_delay = setldel                               |              0e+00 |
| incurred = cumpaid + OCL                               |              1e-02 |
| cumpaid = cumulative payment_inflated, at each payment |              4e-02 |
| last incurred = total payment_inflated                 |              4e-02 |

So:

- **Notification time** is `occurrence_time + notidel`, the time of the claim’s first incurred row; **settlement time** is notification plus `setldel`, its last row and its last payment.
- **Paid to date at time *t*** is the sum of `payment_inflated` over payments at or before *t*; the **case estimate at *t*** is `OCL` on the claim’s last incurred row at or before *t*.
- The claim’s **ultimate cost** is the sum of its `payment_inflated`: the incurred on its last row.

The helpers take notification and settlement times from the incurred rows rather than adding the separately rounded delays, so a claim never lands in a different quarter because of rounding.

## What the helpers add

`read_splice()` adds `claim_id`, numbering claims in the order they were notified, to all three tables. `cut_at_valuation()` drops `claim_no` (whose gaps would reveal how many claims are not yet reported) and the columns no one could know at the valuation: `claim_size` everywhere, `setldel` and `no_payment` from the claims, `payment_size` from the payments. It adds `notification_time`, `notification_period`, `settled` and `settlement_time` (empty while the claim is open). The helpers add money in whole cents and return dollars, so R, pandas and polars agree exactly; the snapshot’s `incurred` is paid to date plus case estimate, which can differ from the CSV’s `incurred` by a cent or two. `build_quarterly_snapshot()` keeps each claim’s future instead, in five columns, for choosing hold-outs and scoring. See [using the data for reserving](reserving.llms.md) for the quarterly snapshot and triangles.

## metadata.json

The data set’s id and parameters (complexity, seed, claims a quarter, inflation, covariates, the economic inflation rate a quarter, `ref_claim`, `time_unit`); the R, SPLICE, SynthETIC and data.table versions it was made with; the rounding; each table’s row count; a SHA-256 of each CSV; and any warnings SynthETIC gave. Re-simulating a data set (see [simulating your own](simulating.llms.md)) should give CSVs with the same hashes.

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
