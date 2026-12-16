# Simulating your own

Every data set here can be re-made, and new ones made, from the repository’s R code. Simulation is R only, since SPLICE is an R package. You need R with the `data.table`, `SPLICE` (1.1.2), `SynthETIC` (1.1.2 or later, for covariates), `digest`, `jsonlite` and `here` packages, and a `zip` program on the path (as on macOS and Linux). Clone the repository and run everything from its root folder.

## One data set: simulate.R

``` sh
Rscript simulate.R complexity=5 seed=42 claims=1500 inflation=0 covariates=3
```

| Argument | Meaning | Default |
|----|----|----|
| `complexity` | SPLICE scenario, 1 to 5 | 5 |
| `seed` | Random seed | 42 |
| `claims` | Mean claims a quarter (Poisson); always 40 quarters | 1500 |
| `inflation` | 0: no economic inflation, superimposed inflation kept; 1: SPLICE’s own rate | 0 |
| `covariates` | 0: none; 1: injury severity; 3: SynthETIC’s example three | 0 |
| `out` | Output folder | `data` |

It writes `<out>/<id>.zip` exactly as the published sets are written, and prints the checks: the inflation loading by claim size, and claim size by injury severity when there are covariates. A 1,500-claim set takes about a minute; a 200-claim set a few seconds.

## Checking you have the published data

Each zip’s `metadata.json` holds a SHA-256 hash of each CSV, so a re-simulation can be compared with the published data without downloading it. Re-simulating c1_s42_n200_inf0_cov3 while building this page gave CSVs with exactly the same hashes as the published ones:

| file | published | re-simulated |
|:---|:---|:---|
| claims.csv | 9afddac7da3b1db1727323609094b17a1f31c97c0ade6e83a953083709b33f85 | 9afddac7da3b1db1727323609094b17a1f31c97c0ade6e83a953083709b33f85 |
| payments.csv | efd66c5ef399bc9fb195b52bf210c92f124359faf5b0fadc7a841c684eeffff5 | efd66c5ef399bc9fb195b52bf210c92f124359faf5b0fadc7a841c684eeffff5 |
| incurred.csv | 55d4a2ac989fb7973b2bbaed4677dec9dd690a511a239fc13282ec7ea22c0c89 | 55d4a2ac989fb7973b2bbaed4677dec9dd690a511a239fc13282ec7ea22c0c89 |

The zips themselves are not byte-for-byte reproducible on another machine (a zip records the files’ times and the tool that made it); the CSVs inside should be. To check a downloaded zip, compare it with `checksums.txt` from the release:

``` sh
shasum -a 256 -c checksums.txt
```

The CSVs are expected to reproduce on any machine with the same package versions (recorded in `metadata.json`), but this has been tested only on the machine that built them.

## Adding a data set to the catalogue

`catalogue.csv` lists the data sets. Its first nine columns (id to description) are written by hand; `build_catalogue.R` fills in the rest. To add one, add a row, then build it:

``` sh
Rscript build_catalogue.R only=c3_s42_n1500_inf0_cov3
```

`only` builds just the named sets (comma-separated) and leaves `catalogue.csv` and `checksums.txt` alone. Without it, the script rebuilds every set (about 15 minutes) and rewrites both, which is how a release is made. Every build first checks the simulation against SPLICE’s own `generate_data()` and its reproducibility, then checks each set; any failed check stops it.

## Beyond the presets

`simulate.R` covers the five complexities, with or without economic inflation and the two covariate choices. `simulate_splice()` in `R/splice_functions.R` goes further. It runs SPLICE’s modules directly, as `generate_data()` does, and adds two arguments that `generate_data()` does not have:

``` r
library(data.table)
library(SynthETIC)
library(SPLICE)
source("R/splice_functions.R")
set_parameters(ref_claim = 200000, time_unit = 1 / 4) # first: the modules read these

raw = simulate_splice(
  n_claims_per_period = 1500,
  n_periods = 40,
  complexity = 5,
  random_seed = 42L,
  covariates_obj = NULL, # a SynthETIC covariates object
  base_rate = 0 # economic inflation a quarter: 0, NA for SPLICE's own, a rate, or a vector
)
```

- **`base_rate`** sets economic inflation: `0` for none (keeping superimposed inflation), `NA` for SPLICE’s own rate for the complexity, a single rate a quarter (0.01 for about 4% a year), or a vector of quarterly rates of length `inflation_length(n_periods)` for a rate that changes.
- **`covariates_obj`** takes any SynthETIC covariates object. `build_single_covariate()` makes one with a single factor, which SynthETIC cannot simulate on its own (see the [traps](traps.llms.md)):

``` r
cov = build_single_covariate(
  name = "region",
  relativities = c(north = 0.8, south = 1, west = 1.5), # size relativities
  level_mix = c(north = 0.5, south = 0.3, west = 0.2) # how often each level occurs
)
raw = simulate_splice(n_claims_per_period = 50, n_periods = 40, complexity = 1, random_seed = 7L,
                     covariates_obj = cov)
claims = attach_covariates(raw)
claims[, .(claims = .N, mean_size = round(mean(claim_size))), keyby = region]
```

    Key: <region>
       region claims mean_size
       <char>  <int>     <num>
    1:  north   1071    149652
    2:  south    626    164295
    3:   west    413    236254

The returned list has SPLICE’s `claim_dataset`, `payment_dataset` and `incurred_dataset` (and `covariates_data`); `attach_covariates()` joins the covariates onto the claims.

To change anything else (the claim size distribution, the delays’ dependence on size, the revision rules), replace the module’s function as the SynthETIC and SPLICE vignettes show (`vignette("SynthETIC-demo", package = "SynthETIC")`, `vignette("SPLICE-demo", package = "SPLICE")`), and run the modules in `simulate_splice()`’s order. Check the result as the repository does: `check_reproducible()` runs a simulation twice and compares every table, `check_inflation()` shows the inflation loading by claim size, and `check_covariate()` claim size by covariate level.
