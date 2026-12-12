# Reading a SPLICE data set and turning it into reserving data: the claims as known at a valuation
# date (training data), a quarterly snapshot of each claim to settlement with claim-history features
# and its future (for hold-outs), paid and incurred triangles, and the actual outstanding to score a
# forecast against.
#
# python/splice_pandas.py and python/splice_polars.py implement the same functions, and
# checks_helpers.R requires all three to give identical results. Change all three together.
#
# No library() or source() calls. The caller needs library(data.table); read_splice() also uses the
# digest package to check downloads.
#
# Conventions, shared by all three implementations:
#   - Time is in quarters. Quarter q is the interval (q - 1, q]; a valuation at quarter v is the end
#     of quarter v, time v, and anything at time <= v is known then. period = ceiling(time).
#   - A claim's notification time is its first incurred row, its settlement time its last (where OCL
#     is 0). Both come from incurred.csv, not from adding the separately rounded delays.
#   - claim_id numbers the claims in notification order (ties by claim_no), so the claims reported
#     by any valuation are exactly 1..R. SPLICE's claim_no runs quarter by quarter of occurrence,
#     and its gaps among reported claims would reveal how many claims are still unreported; the
#     cut drops it.
#   - Paid amounts always come from payments.csv (payment_inflated), case estimates (OCL) from
#     incurred.csv, and incurred = paid + OCL. Every sum is done in whole cents, so R, pandas and
#     polars agree exactly; results are returned in dollars.
#   - Origin is the occurrence quarter; development quarter dev = quarter - occurrence_period + 1.


# Reading ----------------------------------------------------------------------------------------

# The one place the download location is set (with build_catalogue.R and the Python helpers).
release_base = "https://github.com/MLRWP/mlrwp-splice/releases/download"


# Read one data set: list(claims, payments, incurred), SPLICE's three tables with claim_id added.
#
# id       the data set's id, as in catalogue.csv, e.g. "c5_s42_n1500_inf0_cov0".
# source   NULL to download from the GitHub release; or a local folder holding <id>.zip (such as
#          the build's data/ folder), which is read as is.
# release  the release tag to download from.
# cache    where downloads are kept: by default R's per-user cache folder (on macOS
#          ~/Library/Caches/org.R-project.R/R/mlrwp-splice, on Linux ~/.cache/R/mlrwp-splice, on
#          Windows %LOCALAPPDATA%/R/cache/R/mlrwp-splice). Each release has its own subfolder
#          holding its checksums.txt and the zips read so far; a zip is downloaded once and checked
#          against the checksums. Delete the folder to clear it. The Python helpers use
#          ~/.cache/mlrwp-splice instead.
read_splice = function(id, source = NULL, release = "v0.1",
                      cache = tools::R_user_dir("mlrwp-splice", "cache")) {
  if (!is.null(source)) {
    zip_path = file.path(source, paste0(id, ".zip"))
    if (!file.exists(zip_path)) stop("no file ", zip_path)
  } else {
    zip_path = download_splice(id, release, cache)
  }

  work = file.path(tempdir(), paste0("mlrwp-splice-", id))
  unlink(work, recursive = TRUE)
  utils::unzip(zip_path, files = c("claims.csv", "payments.csv", "incurred.csv"), exdir = work)
  data = list(
    claims = fread(file.path(work, "claims.csv")),
    payments = fread(file.path(work, "payments.csv")),
    incurred = fread(file.path(work, "incurred.csv"))
  )
  unlink(work, recursive = TRUE)

  timing = claim_timing(data)
  for (name in names(data)) {
    data[[name]] = merge(timing[, .(claim_no, claim_id)], data[[name]], by = "claim_no", sort = FALSE)
    setcolorder(data[[name]], "claim_id")
  }
  setorder(data$claims, claim_no)
  setorder(data$payments, claim_no, pmt_no)
  setorder(data$incurred, claim_no, txn_time)
  data
}


# Download <id>.zip from the release into the cache (once) and check it against the release's
# checksums.txt. Returns the zip's path.
download_splice = function(id, release, cache) {
  # download.file gives up after getOption("timeout") seconds, 60 by default: too short for a 21 MB
  # zip on a slow line.
  old = options(timeout = max(600, getOption("timeout")))
  on.exit(options(old))
  folder = file.path(cache, release)
  dir.create(folder, recursive = TRUE, showWarnings = FALSE)
  fetch = function(name) {
    path = file.path(folder, name)
    if (!file.exists(path)) {
      url = sprintf("%s/%s/%s", release_base, release, name)
      tmp = paste0(path, ".part")
      ok = tryCatch(
        utils::download.file(url, tmp, mode = "wb", quiet = TRUE) == 0,
        error = function(e) FALSE,
        warning = function(w) FALSE
      )
      if (!ok) {
        unlink(tmp)
        stop(
          "could not download ", url, ". Check that the id is in catalogue.csv and that release ",
          release, " has been published (until it is, read a local build with source = \"data\")."
        )
      }
      file.rename(tmp, path)
    }
    path
  }
  sums = readLines(fetch("checksums.txt"))
  expected = sub(" .*", "", sums[endsWith(sums, paste0(" ", id, ".zip"))])
  if (length(expected) != 1) stop(id, " is not in release ", release, "'s checksums.txt")
  zip_path = fetch(paste0(id, ".zip"))
  if (digest::digest(file = zip_path, algo = "sha256") != expected) {
    unlink(zip_path)
    stop(id, ".zip does not match the release's checksum; it has been deleted, so try again")
  }
  zip_path
}


# Each claim's notification and settlement time (its first and last incurred row) and claim_id.
claim_timing = function(data) {
  inc = data$incurred
  timing = inc[, .(
    notification_time = min(txn_time),
    settlement_time = max(txn_time),
    last_ocl = OCL[which.max(txn_time)]
  ), by = claim_no]
  stopifnot(nrow(timing) == nrow(data$claims), timing$last_ocl == 0)
  timing[, last_ocl := NULL]
  setorder(timing, notification_time, claim_no)
  timing[, claim_id := seq_len(.N)]
  setorder(timing, claim_no)
  timing[]
}


# Whole cents, the unit every sum is done in.
to_cents = function(x) round(x * 100)


# The valuation cut ------------------------------------------------------------------------------

# What is known at the end of quarter `valuation`: claims notified by then, and their payments and
# incurred rows up to then. Columns that could not be known are dropped: claim_no (see claim_id),
# claim_size (the ultimate size) from every table, setldel and no_payment from claims, payment_size
# (the amount before superimposed inflation) from payments. The claims table gains
# notification_time, notification_period, settled, and settlement_time (NA while open).
cut_at_valuation = function(data, valuation) {
  stopifnot(length(valuation) == 1, valuation == round(valuation), valuation >= 1)
  v = valuation
  timing = claim_timing(data)[notification_time <= v]
  timing[, `:=`(
    notification_period = as.integer(ceiling(notification_time)),
    settled = settlement_time <= v
  )]
  timing[settled == FALSE, settlement_time := NA_real_]

  claims = merge(data$claims[, !c("claim_id", "claim_size", "setldel", "no_payment")],
                 timing, by = "claim_no")
  covariate_cols = setdiff(
    names(data$claims),
    c("claim_no", "claim_id", "occurrence_period", "occurrence_time", "claim_size", "notidel",
      "setldel", "no_payment")
  )
  setcolorder(claims, c(
    "claim_id", "occurrence_period", "occurrence_time", "notidel", "notification_time",
    "notification_period", "settled", "settlement_time", covariate_cols
  ))
  claims[, claim_no := NULL]
  setorder(claims, claim_id)

  payments = data$payments[payment_time <= v, !c("claim_no", "claim_size", "setldel", "payment_size")]
  setorder(payments, claim_id, pmt_no)
  incurred = data$incurred[txn_time <= v, !c("claim_no", "claim_size")]
  setorder(incurred, claim_id, txn_time)
  stopifnot(
    payments$claim_id %in% claims$claim_id,
    setequal(unique(incurred$claim_id), claims$claim_id)
  )
  list(claims = claims, payments = payments, incurred = incurred)
}


# The quarterly snapshot -------------------------------------------------------------------------

# One row per claim per quarter end, from the quarter it is notified in to the quarter it settles in:
# the claim as it stood at the end of each quarter, over its whole life. There is no valuation: the
# table runs past any valuation date, and choosing the rows to train and test on is the modeller's
# job. Every column except the last five uses only what was known at the row's quarter end, so the
# rows with quarter <= v are exactly the claims as known at valuation v. Columns:
#
#   claim_id, occurrence_period, notification_period, quarter, dev   keys (dev = quarter -
#                       occurrence_period + 1)
#   occurrence_time, notification_time   when the claim occurred and was notified
#   delay_report        notidel: occurrence to notification
#   settled             settled by the end of this quarter (OCL is then 0)
#   cumpaid, OCL, incurred   paid to date, outstanding case estimate, and their sum
#   qtr_paid            paid in this quarter
#   qtr_ce_change       the change in incurred over this quarter (signed; from 0 in the first quarter)
#   ce_direction        the direction of the quarter's change in the case estimate: 1 up, -1 down,
#                       0 none (1 in the notification quarter, measured from 0)
#   first_ce            the first case estimate, set at notification
#   paid_ratio          cumpaid / max(incurred, 1)
#   num_pmts            payments to date
#   n_ce_changes        case-estimate revisions to date that changed incurred (not counting the first
#                       estimate); n_ce_up raised it, n_ce_down lowered it
#   delay_dev           quarter - notification_time: the claim's maturity
#   staleness           quarter - the latest transaction's time
#   staleness_ce        quarter - the time the case estimate was last set or revised
#   time_since_last_payment  quarter - the last payment's time; before the first payment the
#                       clock runs from NOTIFICATION, so it never equals the calendar date
#   log1_cumpaid, log1_incurred, log1_ocl, log1_qtr_paid   log1p of cumpaid, incurred, OCL, qtr_paid
#   slog1_qtr_ce_change sign(qtr_ce_change) * log1p(abs(qtr_ce_change)): the signed log change
#   ce_growth           log1p(incurred) - log1p(first_ce): growth since the first estimate
#   the covariate columns, if any
#   and the claim's future, the same on every row of a claim, for scoring and choosing hold-outs.
#   Never give them to a model:
#   settlement_time, settlement_period   when the claim settles (its last incurred row)
#   setldel             SPLICE's settlement delay, notification to settlement
#   ultimate            everything the claim pays: its final cumpaid and final incurred
#   claim_size_uninflated  SPLICE's claim_size: the size drawn before any inflation
#
# The changes in the case estimate (ce_direction, n_ce_*) are read from incurred.csv's own incurred
# column, which a payment never moves. incurred here is paid + OCL in whole cents, so qtr_ce_change
# can be a cent or two off zero in a quarter with only payments. Calendar quarter and occurrence
# period are keys; a model given them learns a trend it must extrapolate.
build_quarterly_snapshot = function(data) {
  # The running history at each incurred row. A row's payment count is the number of P rows so far,
  # and its paid to date the cumulative sum of that many payments from payments.csv.
  txn = data$incurred[, .(claim_id, txn_time, txn_type, ocl_cents = to_cents(OCL), csv_cents = to_cents(incurred))]
  setorder(txn, claim_id, txn_time)
  txn[, `:=`(
    is_payment = grepl("P", txn_type, fixed = TRUE),
    is_revision = seq_len(.N) == 1L | grepl("M", txn_type, fixed = TRUE),
    ce_move = fifelse(seq_len(.N) == 1L, 0, csv_cents - shift(csv_cents, fill = 0))
  ), by = claim_id]
  stopifnot(txn[is_revision == FALSE, all(ce_move == 0)])
  txn[, num_pmts := cumsum(is_payment), by = claim_id]

  pay = data$payments[order(claim_id, pmt_no)]
  pay = pay[, .(pmt_no, payment_time, cum_cents = cumsum(to_cents(payment_inflated))), by = claim_id]
  stopifnot(pay[, all(pmt_no == seq_len(.N)), by = claim_id]$V1)
  txn[pay, on = .(claim_id, num_pmts = pmt_no), `:=`(cumpaid_cents = i.cum_cents, pmt_time = i.payment_time)]
  txn[num_pmts == 0, cumpaid_cents := 0]
  stopifnot(txn[is_payment == TRUE, all(pmt_time == txn_time)])

  txn[, incurred_cents := cumpaid_cents + ocl_cents]
  txn[, `:=`(
    last_payment_time = nafill(fifelse(is_payment, txn_time, NA_real_), type = "locf"),
    last_revision_time = nafill(fifelse(is_revision, txn_time, NA_real_), type = "locf"),
    n_ce_up = cumsum(ce_move > 0),
    n_ce_down = cumsum(ce_move < 0),
    first_ce_cents = incurred_cents[1]
  ), by = claim_id]
  ultimate = pay[, .(ultimate_cents = cum_cents[.N]), by = claim_id]

  # The quarter ends, and the latest row at or before each (a rolling join)
  claims = merge(data$claims, claim_timing(data)[, .(claim_no, notification_time, settlement_time)], by = "claim_no")
  claims = merge(claims, ultimate, by = "claim_id", all.x = TRUE)
  claims[is.na(ultimate_cents), ultimate_cents := 0]
  claims[, `:=`(
    notification_period = as.integer(ceiling(notification_time)),
    settlement_period = as.integer(ceiling(settlement_time))
  )]
  grid = claims[, .(quarter = seq(notification_period, settlement_period)), by = claim_id]
  grid[, row_time := as.numeric(quarter)]
  txn[, row_time := txn_time]
  dt = txn[grid, on = .(claim_id, row_time), roll = TRUE, mult = "last"]
  stopifnot(nrow(dt) == nrow(grid), !anyNA(dt$txn_time))
  dt = merge(dt, claims, by = "claim_id")
  setorder(dt, claim_id, quarter)

  dt[, `:=`(
    qtr_paid_cents = cumpaid_cents - shift(cumpaid_cents, fill = 0),
    qtr_ce_change_cents = incurred_cents - shift(incurred_cents, fill = 0),
    qtr_csv_change = csv_cents - shift(csv_cents, fill = 0)
  ), by = claim_id]
  # A claim's last row is its settlement: paid in full, nothing outstanding
  stopifnot(dt[, .SD[.N], by = claim_id][, all(ocl_cents == 0 & incurred_cents == ultimate_cents)])

  covariate_cols = setdiff(names(data$claims), c(
    "claim_no", "claim_id", "occurrence_period", "occurrence_time", "claim_size", "notidel",
    "setldel", "no_payment"
  ))
  out = dt[, .(
    claim_id,
    occurrence_period,
    notification_period,
    quarter,
    dev = quarter - occurrence_period + 1L,
    occurrence_time,
    notification_time,
    delay_report = notidel,
    settled = settlement_time <= quarter,
    cumpaid = cumpaid_cents / 100,
    OCL = ocl_cents / 100,
    incurred = incurred_cents / 100,
    qtr_paid = qtr_paid_cents / 100,
    qtr_ce_change = qtr_ce_change_cents / 100,
    ce_direction = as.integer(sign(qtr_csv_change)),
    first_ce = first_ce_cents / 100,
    paid_ratio = (cumpaid_cents / 100) / pmax(incurred_cents / 100, 1),
    num_pmts,
    n_ce_changes = n_ce_up + n_ce_down,
    n_ce_up,
    n_ce_down,
    delay_dev = quarter - notification_time,
    staleness = quarter - txn_time,
    staleness_ce = quarter - last_revision_time,
    time_since_last_payment = quarter - fifelse(is.na(last_payment_time), notification_time, last_payment_time)
  )]
  out[, `:=`(
    log1_cumpaid = log1p(cumpaid),
    log1_incurred = log1p(incurred),
    log1_ocl = log1p(OCL),
    log1_qtr_paid = log1p(qtr_paid),
    slog1_qtr_ce_change = sign(qtr_ce_change) * log1p(abs(qtr_ce_change)),
    ce_growth = log1p(incurred) - log1p(first_ce)
  )]
  if (length(covariate_cols) > 0) {
    out = cbind(out, dt[, ..covariate_cols])
  }
  out = cbind(out, dt[, .(
    settlement_time,
    settlement_period,
    setldel,
    ultimate = ultimate_cents / 100,
    claim_size_uninflated = claim_size
  )])
  out[]
}


# Triangles --------------------------------------------------------------------------------------

# A paid or incurred triangle at the valuation, in long form: one row per occurrence quarter
# (1..valuation) and development quarter (1..valuation - occurrence_period + 1), with the
# incremental and cumulative amounts. Every cell is present (zero where nothing happened).
#
# paid      payment_inflated by occurrence quarter and payment quarter.
# incurred  paid + OCL at each quarter end, summed over the claims reported by then. A settled
#           claim stays in at its final paid amount.
build_triangle = function(data, valuation, type = c("paid", "incurred")) {
  type = match.arg(type)
  v = as.integer(valuation)
  if (type == "paid") {
    cut = cut_at_valuation(data, valuation)
    moves = cut$payments[, .(cents = sum(to_cents(payment_inflated))), by = .(occurrence_period, quarter = payment_period)]
  } else {
    q = build_quarterly_snapshot(data)[quarter <= v]
    q[, cents := to_cents(incurred) - shift(to_cents(incurred), fill = 0), by = claim_id]
    moves = q[, .(cents = sum(cents)), by = .(occurrence_period, quarter)]
  }
  moves[, dev := quarter - occurrence_period + 1L]

  grid = CJ(occurrence_period = seq_len(v), dev = seq_len(v))[occurrence_period + dev - 1L <= v]
  tri = merge(grid, moves[, .(occurrence_period, dev, cents)], by = c("occurrence_period", "dev"), all.x = TRUE)
  stopifnot(nrow(tri) == nrow(grid))
  tri[is.na(cents), cents := 0]
  setorder(tri, occurrence_period, dev)
  tri[, cum_cents := cumsum(cents), by = occurrence_period]
  tri[, .(occurrence_period, dev, incremental = cents / 100, cumulative = cum_cents / 100)]
}


# The answer -------------------------------------------------------------------------------------

# What actually happened after the valuation: the one function that reads past it. Claims that
# occur after the valuation are left out.
#
# by = "occurrence"  one row per occurrence quarter 1..valuation: n_reported, n_unreported,
#                    paid_to_date, case_estimate (OCL at the valuation), outstanding_reported
#                    (future payments on claims reported by the valuation), outstanding_unreported
#                    (payments on claims not yet reported: the IBNR), outstanding, ultimate.
# by = "claim"       one row per claim reported by the valuation: claim_id, occurrence_period,
#                    settled, paid_to_date, case_estimate, outstanding (future payments), ultimate.
#
# paid_to_date + outstanding = ultimate exactly, and outstanding_reported + outstanding_unreported
# = outstanding.
actual_outstanding = function(data, valuation, by = c("occurrence", "claim")) {
  by = match.arg(by)
  v = valuation
  timing = claim_timing(data)
  claims = merge(data$claims[occurrence_period <= v, .(claim_no, occurrence_period)], timing, by = "claim_no")
  claims[, reported := notification_time <= v]

  pay = merge(data$payments[, .(claim_no, payment_time, cents = to_cents(payment_inflated))],
              claims[, .(claim_no)], by = "claim_no")
  per_claim = pay[, .(paid_cents = sum(cents[payment_time <= v]), future_cents = sum(cents[payment_time > v])),
                  by = claim_no]
  ocl = data$incurred[txn_time <= v][order(claim_no, txn_time)][, .(ocl_cents = to_cents(OCL[.N])), by = claim_no]
  claims = merge(claims, per_claim, by = "claim_no", all.x = TRUE)
  claims = merge(claims, ocl, by = "claim_no", all.x = TRUE)
  for (col in c("paid_cents", "future_cents", "ocl_cents")) {
    set(claims, which(is.na(claims[[col]])), col, 0)
  }

  if (by == "claim") {
    out = claims[reported == TRUE, .(
      claim_id,
      occurrence_period,
      settled = settlement_time <= v,
      paid_to_date = paid_cents / 100,
      case_estimate = ocl_cents / 100,
      outstanding = future_cents / 100,
      ultimate = (paid_cents + future_cents) / 100
    )]
    setorder(out, claim_id)
    return(out[])
  }

  agg = claims[, .(
    n_reported = sum(reported),
    n_unreported = sum(!reported),
    paid_cents = sum(paid_cents),
    ocl_cents = sum(ocl_cents),
    out_rep_cents = sum(future_cents[reported]),
    out_unrep_cents = sum(future_cents[!reported])
  ), by = occurrence_period]
  out = merge(data.table(occurrence_period = seq_len(as.integer(v))), agg, by = "occurrence_period", all.x = TRUE)
  for (col in setdiff(names(out), "occurrence_period")) {
    set(out, which(is.na(out[[col]])), col, 0)
  }
  out[, .(
    occurrence_period,
    n_reported = as.integer(n_reported),
    n_unreported = as.integer(n_unreported),
    paid_to_date = paid_cents / 100,
    case_estimate = ocl_cents / 100,
    outstanding_reported = out_rep_cents / 100,
    outstanding_unreported = out_unrep_cents / 100,
    outstanding = (out_rep_cents + out_unrep_cents) / 100,
    ultimate = (paid_cents + out_rep_cents + out_unrep_cents) / 100
  )]
}
