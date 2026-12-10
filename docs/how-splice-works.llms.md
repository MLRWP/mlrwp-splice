# How SPLICE simulates a claim

SPLICE simulates one claim at a time, in eleven steps (the papers call them modules). The first eight are **SynthETIC**’s and give the claim and its payments; the last three are **SPLICE**’s and add the case estimates. Each step can depend on what earlier steps drew, which is how SPLICE builds in, for example, large claims taking longer to settle. Each step’s distribution can be replaced; the data sets here use the defaults, with the delays and inflation set by the [complexity](complexities.llms.md).

The defaults were, in the papers’ words, “loosely calibrated” to “a specific (but anonymous) Auto Bodily Injury portfolio”. Money is scaled by a reference claim size, `ref_claim`, set here to 200,000, and time is in quarters. The amounts below are at that scale.

## The claim and its payments (SynthETIC)

1.  **Occurrence.** The number of claims in each occurrence quarter is Poisson, with the same mean in every quarter (1,500 or 200 here), and each claim’s occurrence time is uniform within its quarter.
2.  **Size.** The claim’s total cost in constant dollars (before any inflation), from a power normal distribution: claim size to the power 0.2 is normal with mean 9.5 and standard deviation 3, truncated below at 30. With covariates, each claim then draws levels of the covariates and its size is rescaled by their relativities, keeping the total of all claim sizes unchanged.
3.  **Notification delay**, from occurrence to notification: Weibull. Its mean is 1 quarter on complexity 1 and falls with claim size on the others, from 3 quarters for the smallest claims to 1 quarter for the largest.
4.  **Settlement delay**, from notification to settlement: Weibull, with mean rising with claim size, `6 + 4 log(size / 20,000)` quarters, kept between 1 and 25. Complexities 3 and 5 shorten it for later occurrence quarters.
5.  **Number of payments.** Small claims settle in one or two payments (claims up to 7,500) or two or three (up to 15,000); larger claims take at least four, with the average rising with size to at most eight.
6.  **Payment sizes** in constant dollars, which add up to the claim size. The last two payments carry most of a large claim: 75% on average for a claim of 20,000, more for larger claims. The last is a small final payment, such as legal costs.
7.  **Payment times.** The gaps between payments add up to the settlement delay, so the last payment is at settlement.
8.  **Inflation**, which turns each constant-dollar payment into the amount actually paid. Base (economic) inflation compounds with payment time; superimposed inflation can depend on the payment time, the occurrence time and the claim size. The data sets here switch base inflation off except in group F, and keep SPLICE’s superimposed inflation.

## The case estimates (SPLICE)

9.  **Major revisions**: a change of view on the claim’s total cost, which multiplies the incurred estimate (paid plus outstanding). Notification is the first. Claims up to 15,000 have no more; larger claims may have one more, and claims over 50,000 up to two more, likelier for larger claims. The last can coincide with the second-to-last payment, usually the main settlement payment.
10. **Minor revisions**: adjustments of detail, which multiply the outstanding case estimate rather than the incurred. Each payment carries one with probability one half, and a few more fall between payments (up to three on average). They tend to be upward early in a claim’s life and downward late.
11. **The case estimate history.** SPLICE builds it backwards from settlement, where the incurred estimate equals what was paid, applying the revisions in reverse order. At every revision the incurred estimate must be at least the paid to date divided by 0.95, and the revisions are raised where needed to keep it so. A payment with no revision leaves the incurred estimate unchanged and reduces the outstanding.

Two consequences matter when you model the data:

- **Case estimates end at the right answer but start low on claims that will grow.** Every major revision after notification is upward: in `c5_s42_n200_inf0_cov3` the smallest factor is 1.58 and the median 5.3. Because SPLICE works backwards from the final cost, dividing by these factors, the 35% of claims that have a later major revision end at 7.9 times their first estimate in total; the others end at 1.00 times it. So the case estimates understate the open claims, and most of all the young ones, whose major revisions are still to come. Larger claims are likelier to have them.
- **Every claim is notified, every claim settles, and the last row of its history is its settlement**, with nothing outstanding. There are no reopenings and no claims closed with nothing paid (see [what SPLICE does not do](limits.llms.md)).

## One claim

Claim 10 of the small data set `c5_s42_n200_inf0_cov3`, chosen as the first claim (in notification order) with a major revision after notification, three or more minor revisions, and five to eight payments. It occurred at time 0.07 and was notified 0.56 quarters later; it settled 8.26 quarters after that, with 6 payments totalling \$145,969.

Its full history in `incurred.csv` (`txn_delay` is time since notification):

| txn_time | txn_delay | txn_type |    cumpaid |        OCL |   incurred | multiplier |
|---------:|----------:|:---------|-----------:|-----------:|-----------:|-----------:|
|     0.63 |      0.00 | Ma       |       0.00 |  11,949.74 |  11,949.74 |       1.00 |
|     2.16 |      1.53 | P        |   5,523.21 |   6,426.53 |  11,949.74 |            |
|     3.47 |      2.84 | Ma       |   5,523.21 |  72,493.32 |  78,016.53 |       6.53 |
|     4.39 |      3.75 | PMi      |  11,106.24 |  63,448.18 |  74,554.42 |       0.95 |
|     5.11 |      4.48 | Ma       |  11,106.24 | 187,262.16 | 198,368.40 |       2.66 |
|     5.89 |      5.25 | PMi      |  17,738.59 | 173,340.94 | 191,079.53 |       0.96 |
|     6.14 |      5.51 | Mi       |  17,738.59 | 156,755.63 | 174,494.21 |       0.90 |
|     6.90 |      6.27 | P        |  24,162.81 | 150,331.41 | 174,494.21 |            |
|     7.96 |      7.33 | PMi      | 137,452.03 |   9,381.19 | 146,833.22 |       0.82 |
|     8.27 |      7.64 | Mi       | 137,452.03 |   8,517.23 | 145,969.25 |       0.91 |
|     8.89 |      8.26 | P        | 145,969.25 |       0.00 | 145,969.25 |            |

The first row is the notification, a major revision that sets the first estimate. Rows starting with `P` are payments: paid to date rises and the outstanding falls by the same amount. The final row is settlement, with nothing outstanding. `multiplier` is the revision’s factor: on the incurred estimate for a major revision, on the outstanding for a minor one, and empty for a payment alone.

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
