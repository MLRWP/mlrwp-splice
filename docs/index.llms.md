# SPLICE data sets for reserving research

**mlrwp-splice** is a set of ready-made simulated claims data sets for reserving research, with the R code that makes them and helpers that turn them into reserving data in R, pandas and polars. It was built for members of the [Machine Learning in Reserving Working Party](https://institute-and-faculty-of-actuaries.github.io/mlr-blog/) (MLRWP), so that the Working Party has common data sets to work on and to compare results across. It is shared more widely in case it helps others.

## Built on SPLICE and SynthETIC

Every data set here was simulated by **SPLICE**, which builds on **SynthETIC**. All work of simulating realistic claims has been implemented by the package authors; this repository only runs their packages with fixed settings and packages the results. Please cite their papers whenever you use the data:

- **SPLICE**, by Benjamin Avanzi, Greg Taylor and Melantha Wang (R package also by William Ho). Avanzi, B., Taylor, G., Wang, M. (2023). SPLICE: A synthetic paid loss and incurred cost experience simulator. *Annals of Actuarial Science* 17(1), 7-35. [doi:10.1017/S1748499522000057](https://doi.org/10.1017/S1748499522000057). [CRAN](https://CRAN.R-project.org/package=SPLICE).
- **SynthETIC**, by Benjamin Avanzi, Greg Taylor, Melantha Wang and Bernard Wong (R package also by William Ho, with Patrick Laub). Avanzi, B., Taylor, G., Wang, M., Wong, B. (2021). SynthETIC: An individual insurance claim simulator with feature control. *Insurance: Mathematics and Economics* 100, 296-308. [doi:10.1016/j.insmatheco.2021.06.004](https://doi.org/10.1016/j.insmatheco.2021.06.004). [CRAN](https://CRAN.R-project.org/package=SynthETIC).

## What this website provides

- **19 data sets** in 6 groups (below). Each is one zip of SPLICE’s three tables as CSV files: claims, payments and incurred (case estimate) histories, 366 MB in all. The zips are published as assets of a GitHub release, so each has a permanent download link.
- **The R code that makes them**, so you can reproduce any set exactly or simulate your own. It does two things SPLICE’s own `generate_data()` cannot: switch economic inflation off while keeping superimposed inflation, and use a single covariate.
- **Helpers in R, pandas and polars** that read a data set, cut it at a valuation date, build a quarterly snapshot of each claim with claim-history features, build paid and incurred triangles, and give the actual outstanding to score a forecast against. The three give identical results.
- **This site**, which explains SPLICE to a new user and shows each step in all three languages.

> **WARNING:**
>
> Each data set holds every claim’s full history, to settlement, including payments long after the last accident quarter. For realistic models, cut the data at a valuation date first, and score against what happened after it: the [quick start](quick-start.llms.md) shows how.

## The data sets

All have 40 accident quarters and quarterly periods. Unless the group says otherwise they have 1,500 claims a quarter on average (Poisson, so 59,817 to 60,262 claims in all), no covariates, and no economic inflation (SPLICE’s superimposed inflation is kept).

Note that the lack of economic inflation in many of the data sets is deliberate and is a departure from SPLICE’s default settings. It recognises that standard reserving methods first bring historical payments to current dollar values prior to modelling them, in effect removing the impact of economic inflation. Super-imposed inflation is a different matter - this is inflation not linked to standard economic change and may result from size inflation (e.g. legislative awards), undetected change-in-mix of claim types, changes in finalisation speed and ordering etc. This is a feature of many data sets, so is retained.

We do provide one data set with economic inflation, group F, which is otherwise identical to group A’s complexity 5. This allows you to see the effect of economic inflation on reserving methods. If there is demand, we can add others.

| group | what | sets | complexities | seeds | claims a quarter | zip MB |
|:---|:---|---:|:---|:---|:---|---:|
| A | Core: the five SPLICE complexities | 5 | 1, 2, 3, 4, 5 | 42 | 1,500 | 110 |
| B | Three covariates: injury severity, age, legal representation | 5 | 1, 2, 3, 4, 5 | 42 | 1,500 | 104 |
| C | One covariate: injury severity | 2 | 1, 5 | 42 | 1,500 | 42 |
| D | Small: 200 claims a quarter, three covariates | 2 | 1, 5 | 42 | 200 | 6 |
| E | Seeds: four more simulations of B’s complexity 5 | 4 | 5 | 43, 44, 45, 46 | 1,500 | 83 |
| F | Economic inflation at SPLICE’s own rate, 2% a year | 1 | 5 | 42 | 1,500 | 22 |

Group E’s seed 42 is B’s complexity 5, so it is not repeated. Group F is A’s complexity 5 with SPLICE’s economic inflation switched on, and nothing else changed.

## Which data set to start with

Here is a suggested order to explore the data sets:

- **To try your code**: c5_s42_n200_inf0_cov3, from group D. It has 8,103 claims and a 2.8 MB zip, and reads in a second. This site’s examples use it.
- **For a first study**: group A. Complexity 1 is chain-ladder conforming, so a method that cannot match the chain ladder there has a problem; complexity 5 is the irregular one, where a claim-level method has something to find and could potentially add significant value over the chain ladder.
- Then group B to see what covariates add, and group E to see how much of a result is the particular simulation.

## X and Y variables

- **Target (Y)**: The data sets will allow you to explore the estimation of ultimate claim size, development factors to ultimate or individual payment amounts.
- **Features (X)**: The raw data sets include some covariates as well as transaction variables.

## Quarterly snapshots

Each data zip also includes a quarterly snapshot of each claim, with the claim-level features that can be derived from the claim history. The helper functions will create these snapshots for you if you wish to simulate additional SPLICE data sets. An example of the data and the columns is shown [here](reserving.llms.md#a-quarterly-snapshot-of-each-claim)

## Licence

The code is under GPL-3, as SPLICE and SynthETIC are. The data and this site’s text are under CC BY 4.0: use them freely, citing this repository and the SPLICE and SynthETIC papers.
