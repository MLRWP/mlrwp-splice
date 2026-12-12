# Simulating SPLICE claims data: the corrected simulation function, the covariate objects and the
# checks every run must pass.
#
# No library() or source() calls: an entry-point script loads the packages and sources this file.
# The caller needs
#
#   library(data.table); library(SynthETIC); library(SPLICE)
#   set_parameters(ref_claim = 200000, time_unit = 1 / 4)   # BEFORE any simulation call
#
# simulate_splice() reproduces the body of SPLICE::generate_data() (SPLICE 1.1.2, GPL-3; package by
# Benjamin Avanzi, Greg Taylor, Melantha Wang and William Ho) with one change: the base (economic)
# inflation rate is an argument. Everything else is stock, and with base_rate = NA it returns
# exactly what generate_data() returns, with or without covariates (check_against_stock()).
#
# Requires SynthETIC >= 1.1.2 when covariates are used. In SynthETIC 1.1.1 and earlier,
# simulate_covariates() called set.seed(NULL), which re-seeds R from the system clock, so every
# draw after the covariates - and so the whole data set - could not be reproduced from the seed.


# Simulation -------------------------------------------------------------------------------------

# The length SynthETIC and SPLICE demand of a base inflation vector. It is counted in QUARTERS, not
# periods - floor(I * time_unit * 4) * 2 - so it is n_periods * 2 only when time_unit is 1/4. Call
# set_parameters() first.
inflation_length = function(n_periods) {
  floor(n_periods * return_parameters()[2] * 4) * 2
}


# n_claims_per_period  Poisson mean claims per period, so the realised count is not exact.
# n_periods            number of occurrence periods, in time units.
# complexity           SPLICE scenario 1-5. 1 is chain-ladder conforming; 5 is the irregular one.
# random_seed          set once, at the top, as generate_data() does.
# covariates_obj       NULL, or a SynthETIC `covariates` object (see example_covariates(),
#                      severity_covariate(), build_single_covariate()).
# base_rate            base (economic) inflation PER TIME UNIT:
#                        0         none; superimposed inflation is kept (the default)
#                        NA        SPLICE's own rate for this complexity (what generate_data() uses)
#                        a scalar  that rate in every period
#                        a vector  used as is; length inflation_length(n_periods)
#
# The inflation vector is never NULL. A NULL base_inflation_vector makes SPLICE's claim_history()
# set `inflated = FALSE`, which builds the incurred history from UN-inflated payments and so drops
# the superimposed inflation too: the opposite of "no economic inflation".
#
# Returns the list generate_data() returns: claim_dataset, payment_dataset, incurred_dataset, and
# covariates_data when covariates are used.
simulate_splice = function(
  n_claims_per_period,
  n_periods = 40,
  complexity = 1,
  random_seed = NULL,
  covariates_obj = NULL,
  base_rate = 0
) {
  if (!is.null(covariates_obj) && utils::packageVersion("SynthETIC") < "1.1.2") {
    stop(
      "Covariates need SynthETIC 1.1.2 or later: earlier versions re-seed from the clock ",
      "inside simulate_covariates(), so the data cannot be reproduced from the seed."
    )
  }
  params = SPLICE:::get_params(as.character(complexity))

  n_quarters = inflation_length(n_periods)
  if (length(base_rate) > 1) {
    stopifnot(length(base_rate) == n_quarters)
    inflation_vector = base_rate
  } else {
    rate = if (is.na(base_rate)) params$base_rate else base_rate
    inflation_vector = rep(rate, times = n_quarters)
  }

  if (!is.null(random_seed)) {
    set.seed(random_seed)
  }

  output = list(claim_dataset = NULL, payment_dataset = NULL, incurred_dataset = NULL)

  freq_vector = claim_frequency(I = n_periods, simfun = stats::rpois, lambda = n_claims_per_period)
  occurrence_times = claim_occurrence(freq_vector)
  claim_sizes = claim_size(freq_vector)

  if (!is.null(covariates_obj) && isa(covariates_obj, "covariates")) {
    # No random_seed here, as in generate_data(): from SynthETIC 1.1.2 the covariates draw from the
    # stream set above. Passing the seed would restart that stream at the seed and reuse the draws
    # already spent on the claim counts.
    claim_size_covariates = claim_size_adj(covariates_obj, claim_sizes)
    output$covariates_data = claim_size_covariates$covariates_data
    claim_sizes = claim_size_covariates$claim_size_adj
  }

  ntfy_delays = claim_notification(freq_vector, claim_sizes, paramfun = params$ntfy_paramfun)
  setl_delays = claim_closure(freq_vector, claim_sizes, paramfun = params$closure_paramfun)
  no_payments = claim_payment_no(freq_vector, claim_sizes)
  payment_sizes = claim_payment_size(freq_vector, claim_sizes, no_payments)
  payment_delays = claim_payment_delay(freq_vector, claim_sizes, no_payments, setl_delays)
  payment_times = claim_payment_time(freq_vector, occurrence_times, ntfy_delays, payment_delays)
  payment_inflated = claim_payment_inflation(
    freq_vector,
    payment_sizes,
    payment_times,
    occurrence_times,
    claim_sizes,
    base_inflation_vector = inflation_vector,
    si_occurrence_function = params$si_occurrence_function,
    si_payment_funtion = params$si_payment_funtion # the typo is SPLICE's
  )

  claims_inst = claims(
    freq_vector,
    occurrence_times,
    claim_sizes,
    ntfy_delays,
    setl_delays,
    no_payments,
    payment_sizes,
    payment_delays,
    payment_times,
    payment_inflated
  )

  output$claim_dataset = generate_claim_dataset(
    frequency_vector = freq_vector,
    occurrence_list = occurrence_times,
    claim_size_list = claim_sizes,
    notification_list = ntfy_delays,
    settlement_list = setl_delays,
    no_payments_list = no_payments
  )
  output$payment_dataset = generate_transaction_dataset(claims_inst, adjust = FALSE)

  major = claim_majRev_freq(claims_inst)
  major = claim_majRev_time(claims_inst, major)
  major = claim_majRev_size(major)
  minor = claim_minRev_freq(claims_inst)
  minor = claim_minRev_time(claims_inst, minor)
  minor = claim_minRev_size(claims_inst, major, minor)
  incurred_history = claim_history(claims_inst, major, minor, base_inflation_vector = inflation_vector)
  output$incurred_dataset = generate_incurred_dataset(claims_inst, incurred_history)

  output
}


# Covariates -------------------------------------------------------------------------------------
#
# A SynthETIC `covariates` object holds two relativity tables over every ordered pair of
# (factor_i, level_ik, factor_j, level_jl). A main effect is the diagonal pair (f, k, f, k); the
# other pairs are interactions.
#   - The "freq" table sets the MIX of levels: each claim's combination of levels is one multinomial
#     draw with probabilities proportional to the product of its pairwise relativities. It does not
#     change the number of claims.
#   - The "sev" table multiplies each claim's size by the product of its pairwise relativities;
#     claim_size_adj.fit() then rescales all sizes so the total claim size is unchanged.

# SynthETIC's example object, test_covariates_obj: legal representation (Y, N), injury severity
# (1-6) and age of claimant (0-15, 15-30, 30-50, 50-65, over 65), with interactions.
example_covariates = function() {
  SynthETIC::test_covariates_obj
}


# A covariates object driven by ONE factor, with main effects only.
#
# name          the factor's name.
# relativities  a NAMED numeric vector: names are the levels (used verbatim), values the size
#               relativity of a claim at that level.
# level_mix     optional NAMED numeric vector over the same levels: the relative probability of
#               each level (SynthETIC's "freq" relativity). NULL makes the levels equally likely.
#
# THE `dummy` FACTOR IS INERT BUT REQUIRED. With a single factor, simulate_covariates() drops the
# one-column table of level combinations to a vector, loses the factor name, and fails with
# "Covariates data is missing covariate factors." A second factor with one level is taken by every
# claim, so it cannot change the mix or the sizes. attach_covariates() drops it.
build_single_covariate = function(name, relativities, level_mix = NULL) {
  levels = names(relativities)
  stopifnot(!is.null(levels), !anyDuplicated(levels))
  if (is.null(level_mix)) {
    level_mix = setNames(rep(1, length(levels)), levels)
  }
  stopifnot(setequal(names(level_mix), levels))

  factors = list(levels, "1")
  names(factors) = c(name, "dummy")
  covariates_obj = covariates(factors)

  for (type in c("sev", "freq")) {
    values = if (type == "sev") relativities else level_mix
    rel = relativity_template(factors)
    rel$relativity = 1
    diagonal = rel$factor_i == name & rel$factor_j == name & rel$level_ik == rel$level_jl
    rel$relativity[diagonal] = values[rel$level_ik[diagonal]]
    covariates_obj = set.covariates_relativity(covariates_obj, rel, freq_sev = type)
  }

  covariates_obj
}


# Injury severity alone, with the example object's own main effects for it (its level mix and size
# relativities), and its interactions with legal representation and age dropped. Read from
# test_covariates_obj rather than typed in, so the two cannot disagree.
severity_covariate = function() {
  example = example_covariates()
  name = "Injury Severity"
  main_effects = function(rel) {
    d = rel[rel$factor_i == name & rel$factor_j == name & rel$level_ik == rel$level_jl, ]
    setNames(d$relativity, d$level_ik)
  }
  build_single_covariate(
    name = name,
    relativities = main_effects(example$relativity_sev),
    level_mix = main_effects(example$relativity_freq)
  )
}


# The covariates object for a catalogue row: 0 none, 1 injury severity, 3 the example's three.
covariates_for = function(n_covariates) {
  switch(
    as.character(n_covariates),
    "0" = NULL,
    "1" = severity_covariate(),
    "3" = example_covariates(),
    stop("n_covariates must be 0, 1 or 3")
  )
}


# The claim table with the simulated covariate levels as columns. covariates_data$data has one row
# per claim IN claim_dataset ORDER and no key, so the join is by row position. Column names are made
# snake_case ("Injury Severity" -> injury_severity) and the inert `dummy` factor is dropped. Levels
# are kept as text.
attach_covariates = function(raw) {
  clm = as.data.table(raw$claim_dataset)
  if (is.null(raw$covariates_data)) {
    return(clm)
  }
  cov = as.data.table(raw$covariates_data$data)
  stopifnot(nrow(cov) == nrow(clm))
  if ("dummy" %in% names(cov)) {
    cov[, dummy := NULL]
  }
  setnames(cov, gsub(" ", "_", tolower(names(cov))))
  for (col in names(cov)) {
    set(cov, j = col, value = as.character(cov[[col]]))
  }
  stopifnot(!any(names(cov) %in% names(clm)))
  cbind(clm, cov)
}


# Data sets --------------------------------------------------------------------------------------
#
# A shipped data set is fixed by five parameters, which make up its id. Every set has 40 quarterly
# occurrence periods; the id does not carry them.
#
# complexity          SPLICE scenario 1-5.
# seed                the random seed.
# claims_per_quarter  Poisson mean claims a quarter.
# inflation           0: no economic inflation (superimposed inflation kept); 1: SPLICE's own rate
#                     for the complexity (0 for complexity 1).
# covariates          0 none, 1 injury severity, 3 SynthETIC's example three (covariates_for()).

dataset_id = function(complexity, seed, claims_per_quarter, inflation, covariates) {
  sprintf(
    "c%d_s%d_n%d_inf%d_cov%d",
    as.integer(complexity), as.integer(seed), as.integer(claims_per_quarter),
    as.integer(inflation), as.integer(covariates)
  )
}


# Simulate one data set. SynthETIC's warnings (such as "More than 3% of the payments were outside
# the bound") are collected rather than printed, and returned with the data so they can be logged
# and recorded in the metadata.
simulate_dataset = function(complexity, seed, claims_per_quarter, inflation, covariates) {
  stopifnot(inflation %in% c(0, 1), covariates %in% c(0, 1, 3))
  collected = new.env()
  collected$warnings = character(0)
  raw = withCallingHandlers(
    simulate_splice(
      n_claims_per_period = claims_per_quarter,
      n_periods = 40,
      complexity = complexity,
      random_seed = as.integer(seed),
      covariates_obj = covariates_for(covariates),
      base_rate = if (inflation == 1) NA else 0
    ),
    warning = function(w) {
      collected$warnings = c(collected$warnings, gsub("\\s+", " ", conditionMessage(w)))
      invokeRestart("muffleWarning")
    }
  )
  base_rate = if (inflation == 1) SPLICE:::get_params(as.character(complexity))$base_rate else 0
  params = list(
    id = dataset_id(complexity, seed, claims_per_quarter, inflation, covariates),
    complexity = as.integer(complexity),
    seed = as.integer(seed),
    claims_per_quarter = as.integer(claims_per_quarter),
    quarters = 40L,
    inflation = as.integer(inflation),
    covariates = as.integer(covariates),
    base_rate_per_quarter = base_rate,
    ref_claim = return_parameters()[[1]],
    time_unit = return_parameters()[[2]]
  )
  list(raw = raw, params = params, warnings = collected$warnings)
}


# The money columns of SPLICE's three tables. round_for_csv() writes these to the cent.
money_columns = c("claim_size", "payment_size", "payment_inflated", "incurred", "OCL", "cumpaid")

# Round a table for the CSV (agreed 2026-12-10, to near halve the zips): money to the cent, every
# other double (times, delays, multiplier) to 6 decimal places, so whole-number columns such as
# occurrence_period are untouched. The published CSVs therefore differ from SPLICE's output by
# under a cent; for example payment_inflated / payment_size can read 0.9999999 where SPLICE's own
# value is exactly 1, and incurred can differ from cumpaid + OCL by a cent. Returns a rounded copy.
round_for_csv = function(dt) {
  dt = copy(as.data.table(dt))
  for (col in names(dt)) {
    if (is.double(dt[[col]])) {
      set(dt, j = col, value = round(dt[[col]], if (col %in% money_columns) 2 else 6))
    }
  }
  dt
}


# Write one data set as <out_dir>/<id>.zip holding claims.csv, payments.csv, incurred.csv and
# metadata.json. Returns one summary row: id, row counts, zip size and the zip's sha256.
#
# The CSVs hold SPLICE's tables with SPLICE's column names, rounded by round_for_csv(); claims.csv has
# the covariate columns added (attach_covariates()). eol and scipen are pinned so the CSVs, and so
# their hashes in metadata.json, are the same on every platform.
write_dataset = function(sim, out_dir) {
  id = sim$params$id
  tables = list(
    claims.csv = round_for_csv(attach_covariates(sim$raw)),
    payments.csv = round_for_csv(sim$raw$payment_dataset),
    incurred.csv = round_for_csv(sim$raw$incurred_dataset)
  )

  work = file.path(tempdir(), id)
  unlink(work, recursive = TRUE)
  dir.create(work, recursive = TRUE)
  for (f in names(tables)) {
    fwrite(tables[[f]], file.path(work, f), eol = "\n", scipen = 0L)
  }

  metadata = list(
    id = id,
    parameters = sim$params[setdiff(names(sim$params), "id")],
    versions = list(
      R = paste(R.version$major, R.version$minor, sep = "."),
      SPLICE = as.character(utils::packageVersion("SPLICE")),
      SynthETIC = as.character(utils::packageVersion("SynthETIC")),
      data.table = as.character(utils::packageVersion("data.table"))
    ),
    csv_rounding = list(money_columns = money_columns, money_digits = 2L, other_digits = 6L),
    rows = lapply(tables, nrow),
    sha256 = lapply(names(tables), function(f) {
      digest::digest(file = file.path(work, f), algo = "sha256")
    }),
    warnings = sim$warnings
  )
  names(metadata$rows) = sub("\\.csv$", "", names(tables))
  names(metadata$sha256) = names(tables)
  jsonlite::write_json(
    metadata, file.path(work, "metadata.json"),
    auto_unbox = TRUE, pretty = TRUE, digits = NA
  )

  files = file.path(work, c(names(tables), "metadata.json"))
  Sys.setFileTime(files, as.POSIXct("2026-01-01", tz = "UTC"))
  dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
  zip_path = file.path(out_dir, paste0(id, ".zip"))
  unlink(zip_path)
  status = utils::zip(zip_path, files, flags = "-j -X -q")
  stopifnot(status == 0, file.exists(zip_path))
  unlink(work, recursive = TRUE)

  data.table(
    id = id,
    n_claims = nrow(tables$claims.csv),
    n_payments = nrow(tables$payments.csv),
    n_incurred = nrow(tables$incurred.csv),
    zip_bytes = file.size(zip_path),
    zip_sha256 = digest::digest(file = zip_path, algo = "sha256")
  )
}


# Checks -----------------------------------------------------------------------------------------
#
# Each catches a failure that is otherwise silent.

# With base_rate = NA, simulate_splice() must return exactly what generate_data() returns. Run after
# any package update: it is what licenses calling simulate_splice() "generate_data() with an
# inflation argument".
check_against_stock = function(n_claims_per_period, n_periods = 40, complexity = 1,
                             random_seed = 42L, covariates_obj = NULL) {
  stock = NULL
  invisible(utils::capture.output(
    stock <- suppressWarnings(generate_data(
      n_claims_per_period, n_periods, complexity = complexity, random_seed = random_seed,
      verbose = FALSE, covariates_obj = covariates_obj
    ))
  ))
  ours = suppressWarnings(simulate_splice(
    n_claims_per_period, n_periods, complexity = complexity, random_seed = random_seed,
    covariates_obj = covariates_obj, base_rate = NA
  ))
  tables = c("claim_dataset", "payment_dataset", "incurred_dataset", "covariates_data")
  data.table(
    table = tables,
    identical = vapply(tables, function(k) identical(stock[[k]], ours[[k]]), logical(1))
  )
}


# Two runs at the same seed must agree exactly. Irreproducible data looks entirely plausible, so
# this is the only check that catches a broken seed. The pause matters: a seed that has fallen back
# to the clock can draw the same clock seed twice when two small runs finish within one tick, and
# the check would pass on irreproducible data.
check_reproducible = function(..., random_seed = 42L, gap = 1.1) {
  a = simulate_splice(..., random_seed = random_seed)
  Sys.sleep(gap)
  b = simulate_splice(..., random_seed = random_seed)
  tables = c("claim_dataset", "payment_dataset", "incurred_dataset", "covariates_data")
  data.table(
    table = tables,
    identical = vapply(tables, function(k) identical(a[[k]], b[[k]]), logical(1))
  )
}


# Total inflation loading on each payment, payment_inflated / payment_size. With base_rate = 0 only
# superimposed inflation is left, so:
#   - complexities 1-3: every loading is exactly 1;
#   - complexity 4: above 1 at every size (10% p.a. on all payments after payment time 30);
#   - complexity 5: exactly 1 on claims at or above ref_claim, above 1 on small claims.
# A loading above 1 on a large complexity-5 claim is base inflation that should not be there.
check_inflation = function(raw, ref_claim = return_parameters()[1]) {
  pay = as.data.table(raw$payment_dataset)
  pay[, loading := payment_inflated / payment_size]
  data.table(
    mean_loading_large = mean(pay[claim_size >= ref_claim, loading]),
    max_loading_large = max(pay[claim_size >= ref_claim, loading]),
    mean_loading_small = mean(pay[claim_size < ref_claim / 10, loading])
  )
}


# Claim size by covariate level. Relativities multiply a lognormal draw and are rescaled to keep
# the total, so they will not show exactly, but their ordering and rough spacing must.
check_covariate = function(raw, column) {
  clm = attach_covariates(raw)
  clm[, .(
    n_claims = .N,
    share = .N / nrow(clm),
    mean_claim_size = mean(claim_size),
    median_claim_size = median(claim_size)
  ), keyby = column]
}
