# Using the data for reserving

The data sets hold every claim’s full history, to settlement. Reserving works from what is known at a valuation date, so the first step is always the same: **cut the data at the valuation, fit to the cut, and score against what happened after it.** The helpers do each step, in R, pandas and polars, with identical results: the repository’s `checks_helpers.R` requires all three to agree to the last digit, column types included.

| Step | R | pandas and polars |
|----|----|----|
| Read a data set | `ReadSplice(id)` | `read_splice(id)` |
| Keep what is known at the valuation | `CutAtValuation(data, valuation)` | `cut_at_valuation(data, valuation)` |
| One row per claim per quarter, with history features | `BuildQuarterly(data, valuation)` | `build_quarterly(data, valuation)` |
| Paid or incurred triangle | `BuildTriangle(data, valuation, type)` | `build_triangle(data, valuation, type)` |
| What actually happened next | `ActualOutstanding(data, valuation, by)` | `actual_outstanding(data, valuation, by)` |

Only the last reads past the valuation. Every function takes the full data and cuts it itself, so none can see the future by accident. The examples use the small data set `c5_s42_n200_inf0_cov3` at quarter 40, the end of the last accident quarter; any quarter works as a valuation, and an earlier one leaves more of the future to score against.

## R

``` r
data = ReadSplice("c5_s42_n200_inf0_cov3")
```

## pandas

``` python
data_pd = sp.read_splice("c5_s42_n200_inf0_cov3")
```

## polars

``` python
data_pl = sl.read_splice("c5_s42_n200_inf0_cov3")
```

## The data at a valuation date

`CutAtValuation()` keeps the claims notified by the valuation, and their payments and incurred rows up to it (time \<= valuation). It also drops the columns no one could know then:

- `claim_size` from every table, and `setldel` and `no_payment` from the claims: each gives away the claim’s future;
- `payment_size`, the constant-dollar payment, since inflation is not known in advance;
- `claim_no`. SPLICE numbers claims quarter by quarter of occurrence, so the gaps in the reported claims’ numbers count the claims not yet reported. The cut numbers claims by `claim_id` instead, in order of notification, so the claims reported by any valuation are exactly 1 to *R*.

It adds `notification_time`, `notification_period`, `settled` and `settlement_time` (empty while open) to the claims.

## R

``` r
cut = CutAtValuation(data, valuation = 40)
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

The full data keeps everything, `claim_no` included, so a model’s output for claim `claim_id` can be joined back to the claim’s full history to check a fit.

## A quarterly snapshot of each claim

`BuildQuarterly()` gives one row per reported claim per quarter end, from the quarter it is notified in to the quarter it settles in or the valuation: the claim as it stood at the end of each quarter, with claim-history features for claim-level models, such as a neural network or gradient boosting, that forecast each open claim from its latest row.

## R

``` r
quarterly = BuildQuarterly(data, valuation = 40)
dim(quarterly)
```

    [1] 62036    28

``` r
head(quarterly[claim_id == 1])
```

    Key: <claim_id>
       claim_id occurrence_period notification_period quarter   dev settled cumpaid
          <int>             <int>               <int>   <int> <int>  <lgcl>   <num>
    1:        1                 1                   1       1     1   FALSE    0.00
    2:        1                 1                   1       2     2   FALSE 2900.77
    3:        1                 1                   1       3     3   FALSE 2900.77
    4:        1                 1                   1       4     4   FALSE 2900.77
    5:        1                 1                   1       5     5   FALSE 5910.17
    6:        1                 1                   1       6     6   FALSE 8860.75
            OCL incurred qtr_paid qtr_ce_change num_pmts n_ce_up first_ce
          <num>    <num>    <num>         <num>    <int>   <int>    <num>
    1: 140554.7 140554.7     0.00     140554.66        0       0 140554.7
    2: 137653.9 140554.7  2900.77          0.01        1       0 140554.7
    3: 137653.9 140554.7     0.00          0.00        1       0 140554.7
    4: 180183.3 183084.1     0.00      42529.42        1       1 140554.7
    5: 169261.5 175171.6  3009.40      -7912.46        2       1 140554.7
    6: 161472.2 170332.9  2950.58      -4838.69        3       1 140554.7
       paid_ratio delay_report delay_dev staleness staleness_ce
            <num>        <num>     <num>     <num>        <num>
    1: 0.00000000     0.208259  0.789468  0.789468     0.789468
    2: 0.02063802     0.208259  1.789468  0.285576     1.789468
    3: 0.02063802     0.208259  2.789468  1.285576     2.789468
    4: 0.01584392     0.208259  3.789468  0.772448     0.772448
    5: 0.03373931     0.208259  4.789468  0.684923     0.684923
    6: 0.05202018     0.208259  5.789468  0.539504     0.539504
       time_since_last_payment log1_cumpaid log1_incurred log1_qtr_paid
                         <num>        <num>         <num>         <num>
    1:                0.789468     0.000000      11.85336      0.000000
    2:                0.285576     7.973076      11.85336      7.973076
    3:                1.285576     7.973076      11.85336      0.000000
    4:                2.285576     7.973076      12.11771      0.000000
    5:                0.684923     8.684599      12.07353      8.009828
    6:                0.539504     9.089500      12.04552      7.990096
       slog1_qtr_ce_change    ce_growth legal_representation injury_severity
                     <num>        <num>               <char>           <int>
    1:        11.853358846 0.000000e+00                    Y               1
    2:         0.009950331 7.114619e-08                    Y               1
    3:         0.000000000 7.114619e-08                    Y               1
    4:        10.657974864 2.643475e-01                    Y               1
    5:        -8.976320386 2.201684e-01                    Y               1
    6:        -8.484605948 1.921573e-01                    Y               1
       age_of_claimant
                <char>
    1:            0-15
    2:            0-15
    3:            0-15
    4:            0-15
    5:            0-15
    6:            0-15

## pandas

``` python
quarterly_pd = sp.build_quarterly(data_pd, valuation=40)
quarterly_pd.shape
```

    (62036, 28)

``` python
quarterly_pd[quarterly_pd["claim_id"] == 1].head(6)
```

       claim_id  occurrence_period  notification_period  quarter  dev  settled  cumpaid        OCL   incurred  qtr_paid  \
    0         1                  1                    1        1    1    False     0.00  140554.66  140554.66      0.00   
    1         1                  1                    1        2    2    False  2900.77  137653.90  140554.67   2900.77   
    2         1                  1                    1        3    3    False  2900.77  137653.90  140554.67      0.00   
    3         1                  1                    1        4    4    False  2900.77  180183.32  183084.09      0.00   
    4         1                  1                    1        5    5    False  5910.17  169261.46  175171.63   3009.40   
    5         1                  1                    1        6    6    False  8860.75  161472.19  170332.94   2950.58   

       qtr_ce_change  num_pmts  n_ce_up   first_ce  paid_ratio  delay_report  delay_dev  staleness  staleness_ce  \
    0      140554.66         0        0  140554.66    0.000000      0.208259   0.789468   0.789468      0.789468   
    1           0.01         1        0  140554.66    0.020638      0.208259   1.789468   0.285576      1.789468   
    2           0.00         1        0  140554.66    0.020638      0.208259   2.789468   1.285576      2.789468   
    3       42529.42         1        1  140554.66    0.015844      0.208259   3.789468   0.772448      0.772448   
    4       -7912.46         2        1  140554.66    0.033739      0.208259   4.789468   0.684923      0.684923   
    5       -4838.69         3        1  140554.66    0.052020      0.208259   5.789468   0.539504      0.539504   

       time_since_last_payment  log1_cumpaid  log1_incurred  log1_qtr_paid  slog1_qtr_ce_change     ce_growth  \
    0                 0.789468      0.000000      11.853359       0.000000            11.853359  0.000000e+00   
    1                 0.285576      7.973076      11.853359       7.973076             0.009950  7.114619e-08   
    2                 1.285576      7.973076      11.853359       0.000000             0.000000  7.114619e-08   
    3                 2.285576      7.973076      12.117706       0.000000            10.657975  2.643475e-01   
    4                 0.684923      8.684599      12.073527       8.009828            -8.976320  2.201684e-01   
    5                 0.539504      9.089500      12.045516       7.990096            -8.484606  1.921573e-01   

      legal_representation  injury_severity age_of_claimant  
    0                    Y                1            0-15  
    1                    Y                1            0-15  
    2                    Y                1            0-15  
    3                    Y                1            0-15  
    4                    Y                1            0-15  
    5                    Y                1            0-15  

## polars

``` python
quarterly_pl = sl.build_quarterly(data_pl, valuation=40)
quarterly_pl.shape
```

    (62036, 28)

``` python
quarterly_pl.filter(quarterly_pl["claim_id"] == 1).head(6)
```

shape: (6, 28)

| claim_id | occurrence_period | notification_period | quarter | dev | settled | cumpaid | OCL | incurred | qtr_paid | qtr_ce_change | num_pmts | n_ce_up | first_ce | paid_ratio | delay_report | delay_dev | staleness | staleness_ce | time_since_last_payment | log1_cumpaid | log1_incurred | log1_qtr_paid | slog1_qtr_ce_change | ce_growth | legal_representation | injury_severity | age_of_claimant |
|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|----|
| i64 | i64 | i64 | i64 | i64 | bool | f64 | f64 | f64 | f64 | f64 | i64 | i64 | f64 | f64 | f64 | f64 | f64 | f64 | f64 | f64 | f64 | f64 | f64 | f64 | str | i64 | str |
| 1 | 1 | 1 | 1 | 1 | false | 0.0 | 140554.66 | 140554.66 | 0.0 | 140554.66 | 0 | 0 | 140554.66 | 0.0 | 0.208259 | 0.789468 | 0.789468 | 0.789468 | 0.789468 | 0.0 | 11.853359 | 0.0 | 11.853359 | 0.0 | "Y" | 1 | "0-15" |
| 1 | 1 | 1 | 2 | 2 | false | 2900.77 | 137653.9 | 140554.67 | 2900.77 | 0.01 | 1 | 0 | 140554.66 | 0.020638 | 0.208259 | 1.789468 | 0.285576 | 1.789468 | 0.285576 | 7.973076 | 11.853359 | 7.973076 | 0.00995 | 7.1146e-8 | "Y" | 1 | "0-15" |
| 1 | 1 | 1 | 3 | 3 | false | 2900.77 | 137653.9 | 140554.67 | 0.0 | 0.0 | 1 | 0 | 140554.66 | 0.020638 | 0.208259 | 2.789468 | 1.285576 | 2.789468 | 1.285576 | 7.973076 | 11.853359 | 0.0 | 0.0 | 7.1146e-8 | "Y" | 1 | "0-15" |
| 1 | 1 | 1 | 4 | 4 | false | 2900.77 | 180183.32 | 183084.09 | 0.0 | 42529.42 | 1 | 1 | 140554.66 | 0.015844 | 0.208259 | 3.789468 | 0.772448 | 0.772448 | 2.285576 | 7.973076 | 12.117706 | 0.0 | 10.657975 | 0.264347 | "Y" | 1 | "0-15" |
| 1 | 1 | 1 | 5 | 5 | false | 5910.17 | 169261.46 | 175171.63 | 3009.4 | -7912.46 | 2 | 1 | 140554.66 | 0.033739 | 0.208259 | 4.789468 | 0.684923 | 0.684923 | 0.684923 | 8.684599 | 12.073527 | 8.009828 | -8.97632 | 0.220168 | "Y" | 1 | "0-15" |
| 1 | 1 | 1 | 6 | 6 | false | 8860.75 | 161472.19 | 170332.94 | 2950.58 | -4838.69 | 3 | 1 | 140554.66 | 0.05202 | 0.208259 | 5.789468 | 0.539504 | 0.539504 | 0.539504 | 9.0895 | 12.045516 | 7.990096 | -8.484606 | 0.192157 | "Y" | 1 | "0-15" |

| Column | Meaning |
|----|----|
| `claim_id`, `occurrence_period`, `notification_period`, `quarter` | Keys. `quarter` is the quarter end the row describes. |
| `dev` | Development quarter, `quarter - occurrence_period + 1` (1 = the accident quarter). |
| `settled` | Settled by the end of this quarter (`OCL` is then 0). |
| `cumpaid`, `OCL`, `incurred` | Paid to date, the outstanding case estimate, and their sum. |
| `qtr_paid` | Paid in this quarter. |
| `qtr_ce_change` | Change in `incurred` over this quarter, signed (from 0 in the first quarter). |
| `num_pmts` | Payments to date. |
| `n_ce_up` | Revisions to date that raised the incurred estimate. |
| `first_ce` | The first case estimate, set at notification. |
| `paid_ratio` | `cumpaid / max(incurred, 1)`. |
| `delay_report` | Quarters from occurrence to notification. |
| `delay_dev` | Quarters from notification to this quarter end: the claim’s maturity. |
| `staleness` | Quarters since the claim’s last transaction. |
| `staleness_ce` | Quarters since the case estimate was last set or revised. |
| `time_since_last_payment` | Quarters since the last payment; before the first payment, since notification. |
| `log1_cumpaid`, `log1_incurred`, `log1_qtr_paid` | `log(1 + x)` of the money columns. |
| `slog1_qtr_ce_change` | `sign(x) * log(1 + abs(x))` of `qtr_ce_change`: a log that keeps the sign. |
| `ce_growth` | `log1_incurred - log(1 + first_ce)`: growth since the first estimate. |
| covariates | Groups B to E. |

Some things to know before modelling with it:

- **The forecast rows are the open claims’ rows at the valuation**: `quarter == 40` and `settled == FALSE`. The rows for a claim’s earlier quarters describe its past.
- **Dates appear only as delays.** `quarter` and `occurrence_period` are keys, not features. A model given the calendar quarter learns a trend it must extrapolate past the valuation, and in a time-split fit, the occurrence quarter of a training claim says mostly how fast it settled.
- **Time since the last payment** runs from notification before the first payment. Filled with 0 instead, it would equal the calendar date on every claim not yet paid, and smuggle the date back in.
- **A claim’s target**, its ultimate cost, comes from `ActualOutstanding(by = "claim")` (below) when scoring. When fitting, it is known only for claims that settled by the valuation, which settled early and so are smaller than the claims still open: training on settled claims alone is biased toward small claims.

## Triangles

`BuildTriangle()` gives a paid or incurred triangle in long form: one row per occurrence quarter and development quarter up to the valuation, every cell present, with `incremental` and `cumulative`. The incurred triangle carries settled claims at their final paid amount.

## R

``` r
paid = BuildTriangle(data, valuation = 40, type = "paid")
head(paid)
```

    Key: <occurrence_period, dev>
       occurrence_period   dev incremental cumulative
                   <int> <int>       <num>      <num>
    1:                 1     1    20287.03   20287.03
    2:                 1     2   176341.75  196628.78
    3:                 1     3   444834.93  641463.71
    4:                 1     4  1049889.38 1691353.09
    5:                 1     5   814412.54 2505765.63
    6:                 1     6   941179.83 3446945.46

``` r
# As a matrix: occurrence quarters down, development quarters across. (Each cell is one row, so
# dcast does not need to aggregate.)
wide = dcast(paid, occurrence_period ~ dev, value.var = "cumulative")
wide[1:5, 1:6]
```

    Key: <occurrence_period>
       occurrence_period        1         2         3       4       5
                   <int>    <num>     <num>     <num>   <num>   <num>
    1:                 1 20287.03 196628.78  641463.7 1691353 2505766
    2:                 2 24123.39 145033.04  569677.8 1260231 1958079
    3:                 3     0.00 119925.28  529830.7 1053234 2061600
    4:                 4  2031.57  87192.41  455279.9  998455 1951408
    5:                 5 43296.89 230824.98 1437368.8 2056578 2813946

## pandas

``` python
paid_pd = sp.build_triangle(data_pd, valuation=40, type="paid")
paid_pd.head()
```

       occurrence_period  dev  incremental  cumulative
    0                  1    1     20287.03    20287.03
    1                  1    2    176341.75   196628.78
    2                  1    3    444834.93   641463.71
    3                  1    4   1049889.38  1691353.09
    4                  1    5    814412.54  2505765.63

``` python
wide_pd = paid_pd.pivot(index="occurrence_period", columns="dev", values="cumulative")
wide_pd.iloc[:5, :5]
```

    dev                       1          2           3           4           5
    occurrence_period                                                         
    1                  20287.03  196628.78   641463.71  1691353.09  2505765.63
    2                  24123.39  145033.04   569677.79  1260230.74  1958079.31
    3                      0.00  119925.28   529830.67  1053234.42  2061600.31
    4                   2031.57   87192.41   455279.89   998454.96  1951407.66
    5                  43296.89  230824.98  1437368.76  2056578.08  2813946.26

## polars

``` python
paid_pl = sl.build_triangle(data_pl, valuation=40, type="paid")
paid_pl.head()
```

shape: (5, 4)

| occurrence_period | dev | incremental | cumulative |
|-------------------|-----|-------------|------------|
| i64               | i64 | f64         | f64        |
| 1                 | 1   | 20287.03    | 20287.03   |
| 1                 | 2   | 176341.75   | 196628.78  |
| 1                 | 3   | 444834.93   | 641463.71  |
| 1                 | 4   | 1.0499e6    | 1.6914e6   |
| 1                 | 5   | 814412.54   | 2.5058e6   |

``` python
wide_pl = paid_pl.pivot(on="dev", index="occurrence_period", values="cumulative")
wide_pl[:5, :6]
```

shape: (5, 6)

| occurrence_period | 1        | 2         | 3         | 4         | 5        |
|-------------------|----------|-----------|-----------|-----------|----------|
| i64               | f64      | f64       | f64       | f64       | f64      |
| 1                 | 20287.03 | 196628.78 | 641463.71 | 1.6914e6  | 2.5058e6 |
| 2                 | 24123.39 | 145033.04 | 569677.79 | 1.2602e6  | 1.9581e6 |
| 3                 | 0.0      | 119925.28 | 529830.67 | 1.0532e6  | 2.0616e6 |
| 4                 | 2031.57  | 87192.41  | 455279.89 | 998454.96 | 1.9514e6 |
| 5                 | 43296.89 | 230824.98 | 1.4374e6  | 2.0566e6  | 2.8139e6 |

## What actually happened: scoring a forecast

`ActualOutstanding()` is the answer: the payments actually made after the valuation, by occurrence quarter or by claim. It is the only helper that reads past the valuation, so keep it out of anything that fits a model. Claims occurring after the valuation are left out.

- `by = "occurrence"` gives one row per occurrence quarter: the counts of reported and unreported claims, paid to date, the case estimate, the outstanding on reported claims, the outstanding on claims not yet reported (the IBNR), their total and the ultimate.
- `by = "claim"` gives one row per claim reported by the valuation: paid to date, case estimate, outstanding and ultimate.

## R

``` r
actual = ActualOutstanding(data, valuation = 40, by = "occurrence")
tail(actual)
```

    Key: <occurrence_period>
       occurrence_period n_reported n_unreported paid_to_date case_estimate
                   <int>      <int>        <int>        <num>         <num>
    1:                35        191           11   10820516.1      41676116
    2:                36        180           14    8970493.7      31364392
    3:                37        165           37    6478419.9      31353311
    4:                38        129           52    2863727.6      22057670
    5:                39         85          121    1049762.3      13574752
    6:                40         26          162     121403.4       6836361
       outstanding_reported outstanding_unreported outstanding ultimate
                      <num>                  <num>       <num>    <num>
    1:             56282305                1574658    57856963 68677479
    2:             61207798                4372099    65579898 74550391
    3:             49483555                7828186    57311742 63790161
    4:             42016075               15661389    57677464 60541192
    5:             39606384               37856307    77462691 78512454
    6:             10663172               63069520    73732692 73854095

``` r
by_claim = ActualOutstanding(data, valuation = 40, by = "claim")
head(by_claim)
```

       claim_id occurrence_period settled paid_to_date case_estimate outstanding
          <int>             <int>  <lgcl>        <num>         <num>       <num>
    1:        1                 1    TRUE    120971.53             0           0
    2:        2                 1    TRUE    160137.59             0           0
    3:        3                 1    TRUE    111185.56             0           0
    4:        4                 1    TRUE    249373.10             0           0
    5:        5                 1    TRUE     43336.58             0           0
    6:        6                 1    TRUE    109046.72             0           0
        ultimate
           <num>
    1: 120971.53
    2: 160137.59
    3: 111185.56
    4: 249373.10
    5:  43336.58
    6: 109046.72

## pandas

``` python
actual_pd = sp.actual_outstanding(data_pd, valuation=40, by="occurrence")
actual_pd.tail()
```

        occurrence_period  n_reported  n_unreported  paid_to_date  case_estimate  outstanding_reported  \
    35                 36         180            14    8970493.72    31364391.95           61207798.50   
    36                 37         165            37    6478419.86    31353311.36           49483555.20   
    37                 38         129            52    2863727.64    22057670.30           42016075.45   
    38                 39          85           121    1049762.30    13574751.88           39606384.32   
    39                 40          26           162     121403.44     6836361.21           10663172.00   

        outstanding_unreported  outstanding     ultimate  
    35              4372099.16  65579897.66  74550391.38  
    36              7828186.41  57311741.61  63790161.47  
    37             15661388.93  57677464.38  60541192.02  
    38             37856306.92  77462691.24  78512453.54  
    39             63069519.59  73732691.59  73854095.03  

``` python
by_claim_pd = sp.actual_outstanding(data_pd, valuation=40, by="claim")
by_claim_pd.head()
```

       claim_id  occurrence_period  settled  paid_to_date  case_estimate  outstanding   ultimate
    0         1                  1     True     120971.53            0.0          0.0  120971.53
    1         2                  1     True     160137.59            0.0          0.0  160137.59
    2         3                  1     True     111185.56            0.0          0.0  111185.56
    3         4                  1     True     249373.10            0.0          0.0  249373.10
    4         5                  1     True      43336.58            0.0          0.0   43336.58

## polars

``` python
actual_pl = sl.actual_outstanding(data_pl, valuation=40, by="occurrence")
actual_pl.tail()
```

shape: (5, 9)

| occurrence_period | n_reported | n_unreported | paid_to_date | case_estimate | outstanding_reported | outstanding_unreported | outstanding | ultimate |
|----|----|----|----|----|----|----|----|----|
| i64 | i64 | i64 | f64 | f64 | f64 | f64 | f64 | f64 |
| 36 | 180 | 14 | 8.9705e6 | 3.1364e7 | 6.1208e7 | 4.3721e6 | 6.5580e7 | 7.4550e7 |
| 37 | 165 | 37 | 6.4784e6 | 3.1353e7 | 4.9484e7 | 7.8282e6 | 5.7312e7 | 6.3790e7 |
| 38 | 129 | 52 | 2.8637e6 | 2.2058e7 | 4.2016e7 | 1.5661e7 | 5.7677e7 | 6.0541e7 |
| 39 | 85 | 121 | 1049762.3 | 1.3575e7 | 3.9606e7 | 3.7856e7 | 7.7463e7 | 7.8512e7 |
| 40 | 26 | 162 | 121403.44 | 6.8364e6 | 1.0663172e7 | 6.3070e7 | 7.3733e7 | 7.3854e7 |

``` python
by_claim_pl = sl.actual_outstanding(data_pl, valuation=40, by="claim")
by_claim_pl.head()
```

shape: (5, 7)

| claim_id | occurrence_period | settled | paid_to_date | case_estimate | outstanding | ultimate |
|----|----|----|----|----|----|----|
| i64 | i64 | bool | f64 | f64 | f64 | f64 |
| 1 | 1 | true | 120971.53 | 0.0 | 0.0 | 120971.53 |
| 2 | 1 | true | 160137.59 | 0.0 | 0.0 | 160137.59 |
| 3 | 1 | true | 111185.56 | 0.0 | 0.0 | 111185.56 |
| 4 | 1 | true | 249373.1 | 0.0 | 0.0 | 249373.1 |
| 5 | 1 | true | 43336.58 | 0.0 | 0.0 | 43336.58 |

A simple benchmark is the case estimates themselves, the forecast of “do nothing”. On this data set at quarter 40 the reported claims’ actual outstanding is 1.426 times their case estimates, and claims not yet reported hold 16% of the total outstanding, which the case estimates do not cover at all.

When scoring a forecast:

- **Report actual / expected on dollar totals** (above 1 is an under-forecast) and a per-claim error such as the mean absolute error. They answer different questions: a total near 1 can be two large errors cancelling, so split it by accident quarter, development quarter or claim type before believing it.
- **Score reported and unreported claims separately.** A claim-level model forecasts the reported claims; the IBNR needs a separate estimate.
- **Use more than one simulation.** Group E holds four more simulations of group B’s complexity 5; a difference between two methods that does not hold across them is not a difference.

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
