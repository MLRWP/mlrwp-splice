# Session information

The R and Python this site’s code runs under: R with the packages the pages load, and Python through reticulate with the pinned pandas, polars and numpy. A page’s code re-runs only when its source changes, so this page shows the session of its own last render; a page rendered earlier ran under the versions of that time. The data sets themselves record the R, SPLICE, SynthETIC and data.table versions that made them, in each zip’s `metadata.json` (see the [data dictionary](data-dictionary.llms.md)).

## R

``` r
library(SynthETIC)
library(SPLICE)
for (p in c("knitr", "scales", "jsonlite", "here", "digest")) loadNamespace(p)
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
    [1] SPLICE_1.1.2        SynthETIC_1.1.2     plotly_4.12.1      
    [4] ggplot2_4.0.4       data.table_1.18.6.1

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

## Python

``` python
import sys, numpy, pandas, polars
print(sys.version)
```

    3.14.3 (main, Mar 25 2026, 03:28:18) [Clang 22.1.1 ]

``` python
print("numpy", numpy.__version__, "| pandas", pandas.__version__, "| polars", polars.__version__)
```

    numpy 2.5.5 | pandas 3.1.2 | polars 2.2.0
