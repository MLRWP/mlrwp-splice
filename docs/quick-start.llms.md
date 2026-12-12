# Quick start

> **WARNING:**
>
> Each data set holds every claim’s full history, to settlement. In the example below, 40% of all the money paid is paid after quarter 40, the last accident quarter, and the last payment is in quarter 92. A model fitted to the whole file has seen the answer. That future is your hold-out: split the data at a valuation date (step 4), fit only to what was known then, and score the forecast against what happened after it.

## 1. Get the helpers

The helpers are one file per language. Copy the one you need into your project.

## R

``` r
# Needs data.table, and digest to check downloads
download.file(
  "https://raw.githubusercontent.com/MLRWP/mlrwp-splice/main/R/reserving_functions.R",
  "reserving_functions.R"
)
library(data.table)
source("reserving_functions.R")
```

## pandas

``` python
# Needs pandas and numpy (versions in python/requirements.txt)
import urllib.request
urllib.request.urlretrieve(
    "https://raw.githubusercontent.com/MLRWP/mlrwp-splice/main/python/splice_pandas.py",
    "splice_pandas.py",
)
import splice_pandas as sp
```

## polars

``` python
# Needs polars and numpy (versions in python/requirements.txt)
import urllib.request
urllib.request.urlretrieve(
    "https://raw.githubusercontent.com/MLRWP/mlrwp-splice/main/python/splice_polars.py",
    "splice_polars.py",
)
import splice_polars as sl
```

## 2. Read a data set

Pick an id from [the data sets](index.llms.md#the-data-sets) and use the code below to read it in. The first time the read function runs, it downloads the zip from the GitHub release, checks it against the release’s checksums, and keeps it in a cache; later reads use the cache.

## R

``` r
data = read_splice("c5_s42_n200_inf0_cov3")
```

``` r
sapply(data, nrow)
```

      claims payments incurred 
        8103    39596    65322 

``` r
head(data$claims)
```

       claim_id claim_no occurrence_period occurrence_time claim_size   notidel
          <int>    <int>             <int>           <num>      <num>     <num>
    1:     2088        1                 1        0.734094   38609.95 11.618848
    2:     1039        2                 1        0.333072    3704.20  7.027627
    3:      561        3                 1        0.515063   44843.22  4.386972
    4:      118        4                 1        0.743975  570657.40  1.238894
    5:      506        5                 1        0.619159  122346.45  3.914789
    6:       56        6                 1        0.626245  182553.36  0.672610
         setldel no_payment legal_representation injury_severity age_of_claimant
           <num>      <int>               <char>           <int>          <char>
    1:  5.664560          4                    Y               2           15-30
    2:  0.980295          1                    Y               1           30-50
    3:  7.809631          5                    Y               2           30-50
    4: 13.976851         11                    Y               3            0-15
    5:  8.923716          4                    Y               2           15-30
    6: 10.851726          5                    Y               2           50-65

## pandas

``` python
data_pd = sp.read_splice("c5_s42_n200_inf0_cov3")
```

``` python
{name: len(table) for name, table in data_pd.items()}
```

    {'claims': 8103, 'payments': 39596, 'incurred': 65322}

``` python
data_pd["claims"].head()
```

       claim_id  claim_no  occurrence_period  occurrence_time  claim_size    notidel    setldel  no_payment  \
    0      2088         1                  1         0.734094    38609.95  11.618848   5.664560           4   
    1      1039         2                  1         0.333072     3704.20   7.027627   0.980295           1   
    2       561         3                  1         0.515063    44843.22   4.386972   7.809631           5   
    3       118         4                  1         0.743975   570657.40   1.238894  13.976851          11   
    4       506         5                  1         0.619159   122346.45   3.914789   8.923716           4   

      legal_representation  injury_severity age_of_claimant  
    0                    Y                2           15-30  
    1                    Y                1           30-50  
    2                    Y                2           30-50  
    3                    Y                3            0-15  
    4                    Y                2           15-30  

## polars

``` python
data_pl = sl.read_splice("c5_s42_n200_inf0_cov3")
```

``` python
{name: table.height for name, table in data_pl.items()}
```

    {'claims': 8103, 'payments': 39596, 'incurred': 65322}

``` python
data_pl["claims"].head()
```

shape: (5, 11)

| claim_id | claim_no | occurrence_period | occurrence_time | claim_size | notidel | setldel | no_payment | legal_representation | injury_severity | age_of_claimant |
|----|----|----|----|----|----|----|----|----|----|----|
| i64 | i64 | i64 | f64 | f64 | f64 | f64 | i64 | str | i64 | str |
| 2088 | 1 | 1 | 0.734094 | 38609.95 | 11.618848 | 5.66456 | 4 | "Y" | 2 | "15-30" |
| 1039 | 2 | 1 | 0.333072 | 3704.2 | 7.027627 | 0.980295 | 1 | "Y" | 1 | "30-50" |
| 561 | 3 | 1 | 0.515063 | 44843.22 | 4.386972 | 7.809631 | 5 | "Y" | 2 | "30-50" |
| 118 | 4 | 1 | 0.743975 | 570657.4 | 1.238894 | 13.976851 | 11 | "Y" | 3 | "0-15" |
| 506 | 5 | 1 | 0.619159 | 122346.45 | 3.914789 | 8.923716 | 4 | "Y" | 2 | "15-30" |

> **NOTE:**
>
> This site reads the same zips from a local build of the data (`read_splice("c5_s42_n200_inf0_cov3", source = "data")` in all three languages), which is also how you read data sets you simulate yourself. The code shown is what you run to download from github, add the `source` argument to read from a local folder.

### Downloading a zip yourself

The helpers are a convenience, not a requirement. Each zip is an ordinary archive of three CSV files and `metadata.json`, so you can download it yourself, from the [catalogue](catalogue.llms.md) or the [release page](https://github.com/MLRWP/mlrwp-splice/releases/tag/v0.1), unzip it, and read the CSVs with any tool. To check a download against the release’s `checksums.txt`, run `grep <id> checksums.txt | shasum -a 256 -c -` (macOS or Linux) in the folder holding both. Read this way, the tables are exactly SPLICE’s: the `claim_id` the helpers add is not in the files, and the other helpers expect what `read_splice()` returns. To use the helpers on a zip you downloaded, pass the folder holding it: `read_splice(id, source = "folder")` reads it without downloading.

### Where the downloads are kept

The cache is a folder on your own machine. R and Python keep separate ones:

|  | Cache folder |
|----|----|
| R on macOS | `~/Library/Caches/org.R-project.R/R/mlrwp-splice` |
| R on Linux | `~/.cache/R/mlrwp-splice` |
| R on Windows | `%LOCALAPPDATA%\R\cache\R\mlrwp-splice` |
| pandas and polars, any system | `~/.cache/mlrwp-splice` (on Windows, `C:\Users\<you>\.cache\mlrwp-splice`) |

R’s folder is its standard per-user cache, so `tools::R_user_dir("mlrwp-splice", "cache")` prints it on any machine.

- Inside the cache there is one folder per release, such as `v0.1/`, holding that release’s `checksums.txt` and each zip you have read. The zips are not unzipped there.
- A file already in the cache is never downloaded again. A zip that fails its checksum is deleted.
- To keep the cache somewhere else, pass `cache =`: `read_splice(id, cache = "~/splice-cache")`, in any of the three languages. Giving R and Python the same folder means each zip is downloaded once, not once per language.
- To clear it, delete the folder; the next read downloads again. All the data sets together take about 366 MB.
- Reading from a folder with `source =` skips the cache altogether.

## 3. What is in it

Three tables, with SPLICE’s own column names, joined on `claim_no`:

- **claims**: one row per claim. When it occurred, its size, how long it took to be notified (`notidel`) and then to settle (`setldel`), and its number of payments; in groups B to E, its covariates.
- **payments**: one row per payment. When it was paid and how much, before inflation (`payment_size`) and after (`payment_inflated`, the amount actually paid).
- **incurred**: one row per transaction: a payment, a revision of the case estimate, or both. The outstanding case estimate after it (`OCL`), paid to date (`cumpaid`) and their sum (`incurred`).

Time is measured in quarters from the start of the first accident quarter, so quarter *q* is the interval (*q* - 1, *q*\]. The helpers add `claim_id`, which numbers the claims in the order they were notified (see step 4).

## 4. Training data: cut at a valuation date

Keep what happens after the valuation for testing, and make sure none of it reaches the training data. `cut_at_valuation()` gives the training side: what was known at the end of a quarter, the claims notified by then, and their payments and case estimates up to then. It also drops the columns no one could know then, such as a claim’s ultimate size and its settlement delay. It renumbers the claims too: SPLICE numbers them quarter by quarter of occurrence, so gaps among the reported claims’ numbers would give away how many claims are not yet reported. In the cut they are numbered 1 to *R* in order of notification, with `claim_id`.

## R

``` r
cut = cut_at_valuation(data, valuation = 40)
sapply(cut, nrow)
```

      claims payments incurred 
        7696    31491    52862 

``` r
head(cut$claims)
```

       claim_id occurrence_period occurrence_time  notidel notification_time
          <int>             <int>           <num>    <num>             <num>
    1:        1                 1        0.002273 0.208259          0.210532
    2:        2                 1        0.136296 0.173552          0.309848
    3:        3                 1        0.136490 0.230277          0.366767
    4:        4                 1        0.001381 0.391623          0.393004
    5:        5                 1        0.304098 0.140662          0.444760
    6:        6                 1        0.353350 0.130109          0.483459
       notification_period settled settlement_time legal_representation
                     <int>  <lgcl>           <num>               <char>
    1:                   1    TRUE       12.327891                    Y
    2:                   1    TRUE        3.915892                    Y
    3:                   1    TRUE       14.490391                    Y
    4:                   1    TRUE       12.927891                    Y
    5:                   1    TRUE        1.195786                    Y
    6:                   1    TRUE        4.306590                    Y
       injury_severity age_of_claimant
                 <int>          <char>
    1:               1            0-15
    2:               1           30-50
    3:               1         over 65
    4:               3            0-15
    5:               5           50-65
    6:               1           15-30

## pandas

``` python
cut_pd = sp.cut_at_valuation(data_pd, valuation=40)
{name: len(table) for name, table in cut_pd.items()}
```

    {'claims': 7696, 'payments': 31491, 'incurred': 52862}

``` python
cut_pd["claims"].head()
```

       claim_id  occurrence_period  occurrence_time   notidel  notification_time  notification_period  settled  \
    0         1                  1         0.002273  0.208259           0.210532                    1     True   
    1         2                  1         0.136296  0.173552           0.309848                    1     True   
    2         3                  1         0.136490  0.230277           0.366767                    1     True   
    3         4                  1         0.001381  0.391623           0.393004                    1     True   
    4         5                  1         0.304098  0.140662           0.444760                    1     True   

       settlement_time legal_representation  injury_severity age_of_claimant  
    0        12.327891                    Y                1            0-15  
    1         3.915892                    Y                1           30-50  
    2        14.490391                    Y                1         over 65  
    3        12.927891                    Y                3            0-15  
    4         1.195786                    Y                5           50-65  

## polars

``` python
cut_pl = sl.cut_at_valuation(data_pl, valuation=40)
{name: table.height for name, table in cut_pl.items()}
```

    {'claims': 7696, 'payments': 31491, 'incurred': 52862}

``` python
cut_pl["claims"].head()
```

shape: (5, 11)

| claim_id | occurrence_period | occurrence_time | notidel | notification_time | notification_period | settled | settlement_time | legal_representation | injury_severity | age_of_claimant |
|----|----|----|----|----|----|----|----|----|----|----|
| i64 | i64 | f64 | f64 | f64 | i64 | bool | f64 | str | i64 | str |
| 1 | 1 | 0.002273 | 0.208259 | 0.210532 | 1 | true | 12.327891 | "Y" | 1 | "0-15" |
| 2 | 1 | 0.136296 | 0.173552 | 0.309848 | 1 | true | 3.915892 | "Y" | 1 | "30-50" |
| 3 | 1 | 0.13649 | 0.230277 | 0.366767 | 1 | true | 14.490391 | "Y" | 1 | "over 65" |
| 4 | 1 | 0.001381 | 0.391623 | 0.393004 | 1 | true | 12.927891 | "Y" | 3 | "0-15" |
| 5 | 1 | 0.304098 | 0.140662 | 0.44476 | 1 | true | 1.195786 | "Y" | 5 | "50-65" |

At quarter 40, 7,696 of the 8,103 claims have been notified, and 5,955 of those have settled. The other 407 claims have occurred but are not yet reported.

## 5. First plots

Payments by accident quarter, development quarter and calendar quarter, split at the valuation date: what is known at quarter 40 (black) and what is still to be paid (blue). The dashed line marks the valuation. Click a series in the legend to hide or show it.

Everything after the dashed line, and every blue point, is the answer a reserving method is trying to find.

## Next

- [Using the data for reserving](reserving.llms.md): the quarterly snapshot of each claim over its whole life, splitting it into training and hold-out data, triangles, and scoring a forecast against what actually happened.
- [How SPLICE simulates a claim](how-splice-works.llms.md) and [the five complexities](complexities.llms.md).
- [The data dictionary](data-dictionary.llms.md): every column of every table.
- [What SPLICE does not do](limits.llms.md) and the [traps](traps.llms.md).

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

``` python
import sys, numpy, pandas, polars
print(sys.version)
```

    3.12.13 (main, Mar 25 2026, 03:16:06) [Clang 22.1.1 ]

``` python
print("numpy", numpy.__version__, "| pandas", pandas.__version__, "| polars", polars.__version__)
```

    numpy 2.5.5 | pandas 3.1.2 | polars 2.2.0
