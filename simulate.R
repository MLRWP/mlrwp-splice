# ENTRY POINT. Simulate one SPLICE data set and write it as data/<id>.zip (claims.csv, payments.csv,
# incurred.csv, metadata.json), exactly as build_catalogue.R writes the published sets.
#
#   Rscript simulate.R complexity=5 seed=42 claims=1500 inflation=0 covariates=3
#
# Arguments, all optional:
#   complexity  SPLICE scenario 1-5 (default 5)
#   seed        random seed (default 42)
#   claims      Poisson mean claims a quarter (default 1500); 40 quarters always
#   inflation   0 no economic inflation, superimposed inflation kept (default); 1 SPLICE's own rate
#   covariates  0 none (default), 1 injury severity, 3 SynthETIC's example three
#   out         output folder (default data)
#
# Run from the repository root. Covariates need SynthETIC 1.1.2 or later.

library(data.table)
library(SynthETIC)
library(SPLICE)
source(here::here("R", "splice_functions.R"))

a = commandArgs(trailingOnly = TRUE)
a = setNames(sub(".*=", "", a), sub("=.*", "", a))
known = c("complexity", "seed", "claims", "inflation", "covariates", "out")
if (!all(names(a) %in% known)) {
  stop("unknown argument: ", paste(setdiff(names(a), known), collapse = ", "),
       ". Known: ", paste(known, collapse = ", "))
}
Arg = function(name, default) if (name %in% names(a)) a[[name]] else default

complexity = as.integer(Arg("complexity", 5))
seed = as.integer(Arg("seed", 42))
claims = as.integer(Arg("claims", 1500))
inflation = as.integer(Arg("inflation", 0))
covariates = as.integer(Arg("covariates", 0))
out = Arg("out", "data")
out_dir = if (grepl("^(/|~|[A-Za-z]:)", out)) path.expand(out) else here::here(out)

# Global SynthETIC parameters: the monetary scale, and one period = one quarter. Set before any
# simulation call.
set_parameters(ref_claim = 200000, time_unit = 1 / 4)

id = DatasetId(complexity, seed, claims, inflation, covariates)
cat("simulating", id, "...\n")
sim = SimulateDataset(complexity, seed, claims, inflation, covariates)
for (w in sim$warnings) cat("SynthETIC warning:", w, "\n")

cat("\ninflation loading (payment_inflated / payment_size):\n")
print(CheckInflation(sim$raw))
if (covariates > 0) {
  cat("\nclaim size by injury severity:\n")
  print(CheckCovariate(sim$raw, "injury_severity"))
}

summary = WriteDataset(sim, out_dir)
cat("\n")
print(summary[, .(id, n_claims, n_payments, n_incurred, zip_mb = round(zip_bytes / 2^20, 1))])
cat("written:", file.path(out_dir, paste0(id, ".zip")), "\n")
