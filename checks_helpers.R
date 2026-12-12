# ENTRY POINT. Check the reserving helpers: that the R functions are right, and that the R, pandas
# and polars implementations give identical results.
#
#   Rscript checks_helpers.R             # the checks below
#   Rscript checks_helpers.R reads=all   # and every set in catalogue.csv read by all three (section 3)
#
# Run from the repository root after build_catalogue.R (it reads the zips in data/). Python comes
# from reticulate::py_require(), which builds the environment itself (via uv). Any failed check
# stops the script. Takes a few minutes.

library(data.table)
source(here::here("R", "reserving_functions.R"))

# The same pins as python/requirements.txt
reticulate::py_require(c("pandas==3.1.2", "polars==2.2.0", "numpy==2.5.5"))
# convert = FALSE keeps results as Python objects between calls. Converted, a pandas frame would come
# back to Python as a different frame (whole numbers turned to floats).
sp = reticulate::import_from_path("splice_pandas", path = here::here("python"), convert = FALSE)
sl = reticulate::import_from_path("splice_polars", path = here::here("python"), convert = FALSE)
py_item = reticulate::py_get_item

# A Python data frame (pandas or polars) as plain numpy columns, so polars never passes through
# pandas on its way to R.
# Each column's type travels with it, as a numpy kind (i integer, f float, b logical, U text), so a
# whole-number column that is an integer in one implementation and a float in another is caught.
reticulate::py_run_string("
def columns(df):
    out, kinds = {}, []
    for c in df.columns:
        a = df[c].to_numpy()
        kinds.append('U' if a.dtype.kind in 'OUT' else a.dtype.kind)
        if a.dtype == object:
            a = a.astype(str)
        out[c] = a
    return [list(df.columns), out, kinds]
")
py_columns = reticulate::py$columns
r_kind = function(v) {
  if (is.integer(v)) "i" else if (is.double(v)) "f" else if (is.logical(v)) "b" else if (is.character(v)) "U" else class(v)[1]
}

# One table in a common form: a plain data.frame, whole numbers and doubles both as double, every
# missing value as NA.
normalize = function(x) {
  x = as.data.frame(x)
  for (col in names(x)) {
    v = x[[col]]
    if (is.list(v)) v = unlist(v)
    if (is.integer(v)) v = as.numeric(v)
    if (is.double(v)) v[is.nan(v)] = NA
    x[[col]] = as.vector(v)
  }
  rownames(x) = NULL
  x
}
from_python = function(df) {
  cols = py_columns(df)
  x = normalize(setNames(as.data.frame(cols[[2]][cols[[1]]], optional = TRUE), cols[[1]]))
  attr(x, "kinds") = unlist(cols[[3]])
  x
}

# Compare one result across the three implementations: column names, column types, then values.
# Returns TRUE, or prints what differs.
agree = function(label, r, pandas, polars) {
  r_kinds = vapply(as.data.frame(r), r_kind, character(1), USE.NAMES = FALSE)
  r = normalize(r)
  ok = TRUE
  for (other in list(list("pandas", from_python(pandas)), list("polars", from_python(polars)))) {
    o = other[[2]]
    o_kinds = attr(o, "kinds")
    attr(o, "kinds") = NULL
    if (identical(names(r), names(o)) && !identical(r_kinds, o_kinds)) {
      bad = which(r_kinds != o_kinds)
      cat(sprintf("  %-40s %s: column types differ: %s\n", label, other[[1]],
                  paste(sprintf("%s (R %s, %s)", names(r)[bad], r_kinds[bad], o_kinds[bad]), collapse = "; ")))
      ok = FALSE
    }
    if (!identical(names(r), names(o))) {
      cat(sprintf("  %-40s %s: columns differ\n    R:  %s\n    %s: %s\n", label, other[[1]],
                  paste(names(r), collapse = ", "), other[[1]], paste(names(o), collapse = ", ")))
      ok = FALSE
      next
    }
    for (col in names(r)) {
      if (!identical(r[[col]], o[[col]])) {
        n = if (length(r[[col]]) == length(o[[col]])) sum(!mapply(identical, r[[col]], o[[col]])) else NA
        cat(sprintf("  %-40s %s: column %s differs (%s rows; types %s / %s)\n", label, other[[1]], col,
                    n, class(r[[col]]), class(o[[col]])))
        ok = FALSE
      }
    }
  }
  ok
}


# 1. The R helpers are right ---------------------------------------------------------------------
#
# On group D's complexity 5 at three valuations, the last past every payment.

data = read_splice("c5_s42_n200_inf0_cov3", source = here::here("data"))
snapshot = build_quarterly_snapshot(data)
final = actual_outstanding(data, 200, by = "claim")
stopifnot(
  !anyDuplicated(snapshot, by = c("claim_id", "quarter")),
  snapshot[, .SD[.N], by = claim_id][, all(settled & OCL == 0 & quarter == settlement_period)],
  snapshot[, .(u = ultimate[1]), by = claim_id]$u == final$ultimate,
  snapshot$n_ce_up + snapshot$n_ce_down == snapshot$n_ce_changes,
  snapshot$ce_direction %in% c(-1L, 0L, 1L)
)
# The clocks start at notification, never at occurrence: on each claim's first row none exceeds the
# time since notification, and with no transaction after notification in that quarter, all three
# equal it.
first = snapshot[, .SD[1], by = claim_id]
first[, since_notification := quarter - notification_time]
first_qtr_txns = data$incurred[, .(n = sum(ceiling(txn_time) == ceiling(min(txn_time)))), by = claim_id]
first = merge(first, first_qtr_txns, by = "claim_id")
stopifnot(
  first$staleness <= first$since_notification,
  first$staleness_ce <= first$since_notification,
  first$time_since_last_payment <= first$since_notification,
  first[n == 1, all(staleness == since_notification & staleness_ce == since_notification &
                      time_since_last_payment == since_notification)]
)
for (v in c(20, 40, 200)) {
  cut = cut_at_valuation(data, v)
  stopifnot(
    max(cut$payments$payment_time) <= v, max(cut$incurred$txn_time) <= v,
    max(cut$claims$notification_time) <= v,
    identical(cut$claims$claim_id, seq_len(nrow(cut$claims))),
    !any(c("claim_no", "claim_size", "setldel", "no_payment") %in% names(cut$claims)),
    !any(c("claim_no", "claim_size", "setldel", "payment_size") %in% names(cut$payments)),
    !any(c("claim_no", "claim_size") %in% names(cut$incurred))
  )

  occ = actual_outstanding(data, v, by = "occurrence")
  clm = actual_outstanding(data, v, by = "claim")
  stopifnot(
    to_cents(occ$paid_to_date) + to_cents(occ$outstanding) == to_cents(occ$ultimate),
    to_cents(occ$outstanding_reported) + to_cents(occ$outstanding_unreported) == to_cents(occ$outstanding),
    to_cents(clm$paid_to_date) + to_cents(clm$outstanding) == to_cents(clm$ultimate),
    sum(occ$n_reported) == nrow(clm), nrow(clm) == nrow(cut$claims),
    sum(to_cents(clm$outstanding)) == sum(to_cents(occ$outstanding_reported)),
    sum(to_cents(clm$case_estimate)) == sum(to_cents(occ$case_estimate))
  )

  # Each triangle's latest diagonal: paid to date, and paid to date + case estimate
  latest = function(t) t[, .SD[.N], by = occurrence_period]
  lp = latest(build_triangle(data, v, "paid"))
  li = latest(build_triangle(data, v, "incurred"))
  occ_v = occ[occurrence_period <= nrow(lp)]
  stopifnot(
    nrow(lp) == v,
    to_cents(lp$cumulative) == to_cents(occ_v$paid_to_date),
    to_cents(li$cumulative) == to_cents(occ_v$paid_to_date) + to_cents(occ_v$case_estimate)
  )

  # Each claim's latest snapshot row up to the valuation is the claim at the valuation
  q = snapshot[quarter <= v]
  last = q[, .SD[.N], by = claim_id]
  stopifnot(
    !anyDuplicated(q, by = c("claim_id", "quarter")),
    identical(last$claim_id, clm$claim_id),
    to_cents(last$cumpaid) == to_cents(clm$paid_to_date),
    to_cents(last$OCL) == to_cents(clm$case_estimate),
    last$settled == clm$settled,
    q[settled == TRUE, all(OCL == 0)],
    q$staleness >= 0, q$staleness_ce >= 0, q$time_since_last_payment >= 0, q$delay_dev >= 0
  )
  if (v == 200) {
    stopifnot(occ$outstanding == 0, last$settled)
  }
  cat(sprintf("R helpers, valuation %d: %d reported claims, %d snapshot rows, outstanding %.0f - ok\n",
              v, nrow(clm), nrow(q), sum(occ$outstanding)))
}


# 2. R, pandas and polars agree ------------------------------------------------------------------
#
# Group D's two sets (three covariates) and group A's complexity 5 (none), at quarters 20 and 40.

sets = c("c1_s42_n200_inf0_cov3", "c5_s42_n200_inf0_cov3", "c5_s42_n1500_inf0_cov0")
all_ok = TRUE
for (id in sets) {
  r = read_splice(id, source = here::here("data"))
  p = sp$read_splice(id, source = here::here("data"))
  l = sl$read_splice(id, source = here::here("data"))
  for (tab in c("claims", "payments", "incurred")) {
    all_ok = agree(paste(id, "read", tab), r[[tab]], py_item(p, tab), py_item(l, tab)) && all_ok
  }
  all_ok = agree(paste(id, "snapshot"), build_quarterly_snapshot(r),
                 sp$build_quarterly_snapshot(p), sl$build_quarterly_snapshot(l)) && all_ok
  for (v in c(20L, 40L)) {
    label = sprintf("%s v%d", id, v)
    rc = cut_at_valuation(r, v)
    pc = sp$cut_at_valuation(p, v)
    lc = sl$cut_at_valuation(l, v)
    for (tab in c("claims", "payments", "incurred")) {
      all_ok = agree(paste(label, "cut", tab), rc[[tab]], py_item(pc, tab), py_item(lc, tab)) && all_ok
    }
    for (type in c("paid", "incurred")) {
      all_ok = agree(paste(label, "triangle", type), build_triangle(r, v, type),
                     sp$build_triangle(p, v, type), sl$build_triangle(l, v, type)) && all_ok
    }
    for (by in c("occurrence", "claim")) {
      all_ok = agree(paste(label, "outstanding", by), actual_outstanding(r, v, by),
                     sp$actual_outstanding(p, v, by), sl$actual_outstanding(l, v, by)) && all_ok
    }
  }
  cat(id, "compared\n")
}
stopifnot(all_ok)
cat("\nR, pandas and polars agree exactly on every table\n")


# 3. Optional: every set's three tables read the same --------------------------------------------
#
#   Rscript checks_helpers.R reads=all
#
# Reads every zip in catalogue.csv with all three readers (about a minute). Worth running after a
# rebuild: polars, for one, infers column types, and a set the checks above never read could trip it.

a = commandArgs(trailingOnly = TRUE)
a = setNames(sub(".*=", "", a), sub("=.*", "", a))
if (identical(unname(a["reads"]), "all")) {
  for (id in fread(here::here("catalogue.csv"))$id) {
    r = read_splice(id, source = here::here("data"))
    p = sp$read_splice(id, source = here::here("data"))
    l = sl$read_splice(id, source = here::here("data"))
    for (tab in c("claims", "payments", "incurred")) {
      all_ok = agree(paste(id, "read", tab), r[[tab]], py_item(p, tab), py_item(l, tab)) && all_ok
    }
    cat(id, "read\n")
  }
  stopifnot(all_ok)
  cat("\nall", nrow(fread(here::here("catalogue.csv"))), "sets read identically\n")
}
