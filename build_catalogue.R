# ENTRY POINT. Build every data set in catalogue.csv: simulate, check, and write data/<id>.zip; then
# write checksums.txt and fill in catalogue.csv's built columns (counts, zip size, download link).
#
#   Rscript build_catalogue.R                    # all sets, for release v0.1
#   Rscript build_catalogue.R release=v0.2
#   Rscript build_catalogue.R only=c1_s42_n200_inf0_cov3,c5_s42_n200_inf0_cov3
#
# `only` builds the named sets and writes their zips, but leaves catalogue.csv and checksums.txt
# alone. Run from the repository root; the full build takes about 15 minutes. Any failed check
# stops the build.
#
# catalogue.csv's first nine columns (id to description) are the input, edited by hand. The build
# overwrites the rest.

library(data.table)
library(SynthETIC)
library(SPLICE)
source(here::here("R", "splice_functions.R"))

a = commandArgs(trailingOnly = TRUE)
a = setNames(sub(".*=", "", a), sub("=.*", "", a))
stopifnot(all(names(a) %in% c("release", "only")))
release = if ("release" %in% names(a)) a[["release"]] else "v0.1"
only = if ("only" %in% names(a)) strsplit(a[["only"]], ",")[[1]] else NULL

# The one place the download location is set. Helpers in R, pandas and polars carry the same base.
release_base = "https://github.com/MLRWP/mlrwp-splice/releases/download"

out_dir = here::here("data")
input_cols = c(
  "id", "group", "complexity", "seed", "claims_per_quarter", "quarters", "inflation",
  "covariates", "description"
)

set_parameters(ref_claim = 200000, time_unit = 1 / 4)
started = Sys.time()
elapsed = function() sprintf("%.1f min", as.numeric(difftime(Sys.time(), started, units = "mins")))


# The catalogue ----------------------------------------------------------------------------------

catalogue = fread(here::here("catalogue.csv"), colClasses = list(character = "id"))
stopifnot(all(input_cols %in% names(catalogue)))
catalogue = catalogue[, ..input_cols]
stopifnot(
  !anyDuplicated(catalogue$id),
  catalogue$quarters == 40,
  catalogue$id == catalogue[, dataset_id(complexity, seed, claims_per_quarter, inflation, covariates)]
)
stopifnot(all(only %in% catalogue$id))
build = if (is.null(only)) catalogue else catalogue[id %in% only]
cat(nrow(build), "data sets to build, release", release, "\n")


# Gate: the simulation function before any set is built ------------------------------------------
#
# simulate_splice() must equal stock generate_data() (at SPLICE's own inflation rate) and repeat
# exactly at a fixed seed, with no covariates, one and three.

for (k in c(0, 1, 3)) {
  stock = check_against_stock(200, 40, complexity = 5, covariates_obj = covariates_for(k))
  repro = suppressWarnings(check_reproducible(200, 40, complexity = 5, covariates_obj = covariates_for(k)))
  cat(sprintf("gate, %d covariates: equals generate_data() %s, reproducible %s\n",
              k, all(stock$identical), all(repro$identical)))
  stopifnot(all(stock$identical), all(repro$identical))
}


# Known values -----------------------------------------------------------------------------------
#
# Row counts recorded in earlier runs (SynthETIC 1.1.1 and 1.1.2) and in the splice-simulation notes.

known = rbind(
  data.table(id = "c1_s42_n1500_inf0_cov0", n_claims = 60076L, n_payments = 315929L, n_incurred = 542112L),
  data.table(id = "c2_s42_n1500_inf0_cov0", n_claims = 60076L, n_payments = 315929L, n_incurred = 542112L),
  data.table(id = "c3_s42_n1500_inf0_cov0", n_claims = 60076L, n_payments = 315929L, n_incurred = 539692L),
  data.table(id = "c4_s42_n1500_inf0_cov0", n_claims = 60076L, n_payments = 315929L, n_incurred = 542112L),
  data.table(id = "c5_s42_n1500_inf0_cov0", n_claims = 60076L, n_payments = 315929L, n_incurred = 521844L),
  data.table(id = "c1_s42_n200_inf0_cov3", n_claims = 8103L, n_payments = NA, n_incurred = NA),
  data.table(id = "c5_s42_n200_inf0_cov3", n_claims = 8103L, n_payments = NA, n_incurred = NA)
)


# Inflation loading by complexity ----------------------------------------------------------------
#
# payment_inflated / payment_size. With no economic inflation: complexities 1-3 exactly 1
# throughout; 4 above 1 on large claims (10% a year after quarter 30); 5 exactly 1 on large claims
# and above 1 on small ones. With SPLICE's own rate, above 1 on large claims (complexity 1's own
# rate is 0, so it stays exactly 1).
inflation_ok = function(complexity, inflation, chk) {
  one = function(x) abs(x - 1) < 1e-12
  if (complexity == 1) {
    return(one(chk$mean_loading_large) && one(chk$max_loading_large) && one(chk$mean_loading_small))
  }
  if (inflation == 1) {
    return(chk$mean_loading_large > 1)
  }
  switch(
    as.character(complexity),
    "2" = ,
    "3" = one(chk$mean_loading_large) && one(chk$max_loading_large) && one(chk$mean_loading_small),
    "4" = chk$mean_loading_large > 1,
    "5" = one(chk$max_loading_large) && chk$mean_loading_small > 1
  )
}


# Build ------------------------------------------------------------------------------------------

results = vector("list", nrow(build))
for (i in seq_len(nrow(build))) {
  r = build[i]
  cat(sprintf("\n[%d/%d] %s  (%s)\n", i, nrow(build), r$id, elapsed()))
  sim = simulate_dataset(r$complexity, r$seed, r$claims_per_quarter, r$inflation, r$covariates)
  for (w in sim$warnings) cat("  SynthETIC warning:", w, "\n")

  chk = check_inflation(sim$raw)
  cat(sprintf("  inflation loading: large mean %.4f max %.4f, small mean %.4f\n",
              chk$mean_loading_large, chk$max_loading_large, chk$mean_loading_small))
  stopifnot(inflation_ok(r$complexity, r$inflation, chk))

  if (r$covariates > 0) {
    sev = check_covariate(sim$raw, "injury_severity")
    cat("  mean claim size by injury severity 1-6:",
        paste(round(sev$mean_claim_size / 1000), collapse = " / "), "thousand\n")
    # The size relativities order the levels 6 < 1 < 2 < 3 < 4 < 5. Noise can break the order at
    # 200 claims a quarter, where severity 5 has about 80 claims, so assert it on the large sets only.
    if (r$claims_per_quarter >= 1500) {
      stopifnot(!is.unsorted(sev[match(c("6", "1", "2", "3", "4", "5"), injury_severity), mean_claim_size]))
    }
  }

  raw = sim$raw
  pay = as.data.table(raw$payment_dataset)
  results[[i]] = cbind(
    write_dataset(sim, out_dir),
    n_warnings = length(sim$warnings),
    # Paired-design fingerprints, compared after the loop.
    sizes = digest::digest(list(
      as.data.table(raw$claim_dataset)[, .(claim_no, occurrence_period, occurrence_time, claim_size)],
      raw$covariates_data$data
    )),
    claims = digest::digest(raw$claim_dataset),
    payments_uninflated = digest::digest(pay[, !"payment_inflated"])
  )
  rm(sim, raw, pay)
  gc()
}
results = rbindlist(results)
built = merge(build, results, by = "id", sort = FALSE)


# Checks across sets -----------------------------------------------------------------------------

# Known row counts.
k = merge(built[, .(id, n_claims, n_payments, n_incurred)], known, by = "id", suffixes = c("", "_known"))
k_ok = with(k, n_claims == n_claims_known &
  (is.na(n_payments_known) | n_payments == n_payments_known) &
  (is.na(n_incurred_known) | n_incurred == n_incurred_known))
cat("\nknown row counts checked on", nrow(k), "sets:", all(k_ok), "\n")
stopifnot(all(k_ok))

# Complexity changes delays and inflation, never the claims: sets with the same seed, size and
# covariates have the same claim counts, occurrence times, claim sizes and covariate levels.
pairs = built[, .(n_sets = .N, n_distinct = uniqueN(sizes)), by = .(seed, claims_per_quarter, covariates)]
cat("same claims across complexities:", all(pairs$n_distinct == 1), "\n")
stopifnot(pairs$n_distinct == 1)

# Economic inflation changes payment_inflated and the incurred history only: the claim table and
# the uninflated payments are identical with and without it (group F against A's complexity 5).
inf_pairs = built[, .(n_sets = .N, claims = uniqueN(claims), payments = uniqueN(payments_uninflated)),
                  by = .(complexity, seed, claims_per_quarter, covariates)][n_sets > 1]
cat("inflation pairs, same claims and uninflated payments:", nrow(inf_pairs), "pairs,",
    all(inf_pairs$claims == 1 & inf_pairs$payments == 1), "\n")
stopifnot(inf_pairs$claims == 1, inf_pairs$payments == 1)


# Outputs ----------------------------------------------------------------------------------------

summary = built[, .(id, n_claims, n_payments, n_incurred, zip_mb = round(zip_bytes / 2^20, 1), n_warnings)]
cat("\n")
print(summary)
cat("total zip size:", round(sum(built$zip_bytes) / 2^20), "MB\n")

if (is.null(only)) {
  stopifnot(nrow(built) == nrow(catalogue), built$id == catalogue$id)
  built[, `:=`(
    zip_mb = round(zip_bytes / 2^20, 1),
    url = sprintf("%s/%s/%s.zip", release_base, release, id)
  )]
  out = built[, c(input_cols, "n_claims", "n_payments", "n_incurred", "zip_mb", "url"), with = FALSE]
  fwrite(out, here::here("catalogue.csv"), eol = "\n")
  writeLines(sprintf("%s  %s.zip", built$zip_sha256, built$id), here::here("checksums.txt"))
  cat("wrote catalogue.csv and checksums.txt\n")
} else {
  cat("`only` given: catalogue.csv and checksums.txt left as they were\n")
}
cat("done in", elapsed(), "\n")
