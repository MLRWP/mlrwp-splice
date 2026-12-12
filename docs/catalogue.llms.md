# The catalogue

All 19 data sets, with their parameters and sizes. Each is one zip holding `claims.csv`, `payments.csv`, `incurred.csv` and `metadata.json` (see the [data dictionary](data-dictionary.llms.md)). The same list is in the repository as [`catalogue.csv`](https://github.com/MLRWP/mlrwp-splice/blob/main/catalogue.csv), and the zips’ SHA-256 checksums in [`checksums.txt`](https://github.com/MLRWP/mlrwp-splice/blob/main/checksums.txt).

A data set’s id is built from its parameters: `c<complexity>_s<seed>_n<claims a quarter>_inf<0 or 1>_cov<0, 1 or 3>`. `inf1` means economic inflation at SPLICE’s own rate (2% a year); `inf0`, none, with superimposed inflation kept. `cov` counts the covariates: none; injury severity; or injury severity, age of claimant and legal representation. Every set has 40 quarters.

| id | group | complexity | seed | claims a quarter | inflation | covariates | claims | payments | incurred rows | zip MB | description |
|:---|:---|---:|---:|---:|:---|---:|---:|---:|---:|---:|:---|
| [c1_s42_n1500_inf0_cov0](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c1_s42_n1500_inf0_cov0.zip) | A | 1 | 42 | 1,500 | none | 0 | 60,076 | 315,929 | 542,112 | 21.9 | Core: complexity 1, chain-ladder conforming |
| [c2_s42_n1500_inf0_cov0](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c2_s42_n1500_inf0_cov0.zip) | A | 2 | 42 | 1,500 | none | 0 | 60,076 | 315,929 | 542,112 | 21.9 | Core: complexity 2, notification delay depends on claim size |
| [c3_s42_n1500_inf0_cov0](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c3_s42_n1500_inf0_cov0.zip) | A | 3 | 42 | 1,500 | none | 0 | 60,076 | 315,929 | 539,692 | 21.9 | Core: complexity 3, claims settle faster in later accident quarters |
| [c4_s42_n1500_inf0_cov0](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c4_s42_n1500_inf0_cov0.zip) | A | 4 | 42 | 1,500 | none | 0 | 60,076 | 315,929 | 542,112 | 22.4 | Core: complexity 4, superimposed inflation of 10% a year on payments after quarter 30 |
| [c5_s42_n1500_inf0_cov0](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s42_n1500_inf0_cov0.zip) | A | 5 | 42 | 1,500 | none | 0 | 60,076 | 315,929 | 521,844 | 22.0 | Core: complexity 5, irregular: size-dependent delays that drift over time, superimposed inflation on smaller claims |
| [c1_s42_n1500_inf0_cov3](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c1_s42_n1500_inf0_cov3.zip) | B | 1 | 42 | 1,500 | none | 3 | 60,076 | 296,090 | 506,335 | 20.6 | Three covariates: complexity 1 |
| [c2_s42_n1500_inf0_cov3](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c2_s42_n1500_inf0_cov3.zip) | B | 2 | 42 | 1,500 | none | 3 | 60,076 | 296,090 | 506,335 | 20.6 | Three covariates: complexity 2 |
| [c3_s42_n1500_inf0_cov3](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c3_s42_n1500_inf0_cov3.zip) | B | 3 | 42 | 1,500 | none | 3 | 60,076 | 296,090 | 504,541 | 20.6 | Three covariates: complexity 3 |
| [c4_s42_n1500_inf0_cov3](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c4_s42_n1500_inf0_cov3.zip) | B | 4 | 42 | 1,500 | none | 3 | 60,076 | 296,090 | 506,335 | 21.0 | Three covariates: complexity 4 |
| [c5_s42_n1500_inf0_cov3](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s42_n1500_inf0_cov3.zip) | B | 5 | 42 | 1,500 | none | 3 | 60,076 | 296,090 | 487,523 | 20.8 | Three covariates: complexity 5 (also seed 42 of group E) |
| [c1_s42_n1500_inf0_cov1](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c1_s42_n1500_inf0_cov1.zip) | C | 1 | 42 | 1,500 | none | 1 | 60,076 | 297,989 | 510,448 | 20.7 | One covariate, injury severity: complexity 1 |
| [c5_s42_n1500_inf0_cov1](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s42_n1500_inf0_cov1.zip) | C | 5 | 42 | 1,500 | none | 1 | 60,076 | 297,989 | 491,453 | 20.9 | One covariate, injury severity: complexity 5 |
| [c1_s42_n200_inf0_cov3](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c1_s42_n200_inf0_cov3.zip) | D | 1 | 42 | 200 | none | 3 | 8,103 | 39,596 | 68,144 | 2.8 | Small, three covariates: complexity 1 |
| [c5_s42_n200_inf0_cov3](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s42_n200_inf0_cov3.zip) | D | 5 | 42 | 200 | none | 3 | 8,103 | 39,596 | 65,322 | 2.8 | Small, three covariates: complexity 5 |
| [c5_s43_n1500_inf0_cov3](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s43_n1500_inf0_cov3.zip) | E | 5 | 43 | 1,500 | none | 3 | 59,817 | 293,967 | 484,791 | 20.7 | Seeds: complexity 5, three covariates, seed 43 |
| [c5_s44_n1500_inf0_cov3](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s44_n1500_inf0_cov3.zip) | E | 5 | 44 | 1,500 | none | 3 | 59,899 | 296,078 | 487,060 | 20.8 | Seeds: complexity 5, three covariates, seed 44 |
| [c5_s45_n1500_inf0_cov3](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s45_n1500_inf0_cov3.zip) | E | 5 | 45 | 1,500 | none | 3 | 60,262 | 297,103 | 489,485 | 20.9 | Seeds: complexity 5, three covariates, seed 45 |
| [c5_s46_n1500_inf0_cov3](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s46_n1500_inf0_cov3.zip) | E | 5 | 46 | 1,500 | none | 3 | 59,961 | 296,108 | 488,621 | 20.8 | Seeds: complexity 5, three covariates, seed 46 |
| [c5_s42_n1500_inf1_cov0](https://github.com/MLRWP/mlrwp-splice/releases/download/v0.1/c5_s42_n1500_inf1_cov0.zip) | F | 5 | 42 | 1,500 | 2% a year | 0 | 60,076 | 315,929 | 521,844 | 22.3 | Inflation: complexity 5 with SPLICE’s own economic inflation, 2% a year |

Each id links to its zip in the GitHub release. In code, read a data set by its id: the helpers download it, check it against the checksums and cache it (see the [quick start](quick-start.llms.md)).

## Group by group

- **A. Core**: the five complexities, at 1,500 claims a quarter, with no covariates and no economic inflation. Start here.
- **B. Three covariates**: as A, with SynthETIC’s example covariates (injury severity, age of claimant, legal representation). The covariates rescale each claim’s size, so B’s claims differ from A’s (same counts, occurrence times and total claim size).
- **C. One covariate**: injury severity only, with the example’s own severity effects, on complexities 1 and 5.
- **D. Small**: 200 claims a quarter with the three covariates, on complexities 1 and 5, for trying code quickly.
- **E. Seeds**: B’s complexity 5 simulated with four more seeds. Together with B’s (seed 42) they give five simulations of one portfolio, to see how much a result depends on the particular draw.
- **F. Inflation**: A’s complexity 5 with SPLICE’s economic inflation of 2% a year switched on, and nothing else changed.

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
