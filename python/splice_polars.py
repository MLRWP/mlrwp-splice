"""Read a SPLICE data set from mlrwp-splice and turn it into reserving data, with polars.

The same functions as R/reserving_functions.R and python/splice_pandas.py, which give identical
results (checks_helpers.R). Copy this one file into a project; it needs polars and numpy.

    from splice_polars import (read_splice, cut_at_valuation, build_quarterly_snapshot, build_triangle,
                               actual_outstanding)
    data = read_splice("c5_s42_n1500_inf0_cov0")
    train = cut_at_valuation(data, valuation=40)      # what is known at the end of quarter 40
    snapshot = build_quarterly_snapshot(data)         # every claim's whole life, future included

Conventions:
  - Time is in quarters. Quarter q is the interval (q - 1, q]; a valuation at quarter v is the end of
    quarter v, time v, and anything at time <= v is known then. period = ceiling(time).
  - A claim's notification time is its first incurred row, its settlement time its last (where OCL
    is 0).
  - claim_id numbers the claims in notification order (ties by claim_no), so the claims reported by
    any valuation are exactly 1..R. SPLICE's claim_no runs quarter by quarter of occurrence, and
    its gaps among reported claims would reveal how many claims are still unreported; the cut drops
    it.
  - Paid amounts come from payments.csv (payment_inflated), case estimates (OCL) from incurred.csv,
    and incurred = paid + OCL. Every sum is done in whole cents; results are in dollars.
  - Origin is the occurrence quarter; development quarter dev = quarter - occurrence_period + 1.
"""

import hashlib
import urllib.error
import urllib.request
import zipfile
from pathlib import Path

import polars as pl

RELEASE_BASE = "https://github.com/MLRWP/mlrwp-splice/releases/download"
DEFAULT_CACHE = Path.home() / ".cache" / "mlrwp-splice"


# Reading --------------------------------------------------------------------------------------


def read_splice(id, source=None, release="v0.1", cache=None):
    """Read one data set: {"claims", "payments", "incurred"}, SPLICE's tables with claim_id added.

    id       the data set's id, as in catalogue.csv, e.g. "c5_s42_n1500_inf0_cov0".
    source   None to download from the GitHub release; or a local folder holding <id>.zip (such as
             the build's data/ folder), which is read as is.
    release  the release tag to download from.
    cache    where downloads are kept (default ~/.cache/mlrwp-splice). A download is checked against
             the release's checksums.txt.
    """
    if source is not None:
        zip_path = Path(source) / f"{id}.zip"
        if not zip_path.exists():
            raise FileNotFoundError(f"no file {zip_path}")
    else:
        zip_path = _download(id, release, Path(cache).expanduser() if cache else DEFAULT_CACHE)

    with zipfile.ZipFile(zip_path) as z:
        data = {
            name: pl.read_csv(z.read(f"{name}.csv"), infer_schema_length=None)  # types from every row
            for name in ("claims", "payments", "incurred")
        }

    timing = _claim_timing(data)
    for name in data:
        df = timing.select("claim_no", "claim_id").join(data[name], on="claim_no")
        data[name] = df.select(["claim_id"] + [c for c in df.columns if c != "claim_id"])
    data["claims"] = data["claims"].sort("claim_no")
    data["payments"] = data["payments"].sort("claim_no", "pmt_no")
    data["incurred"] = data["incurred"].sort("claim_no", "txn_time")
    return data


def _download(id, release, cache):
    folder = cache / release
    folder.mkdir(parents=True, exist_ok=True)

    def fetch(name):
        path = folder / name
        if not path.exists():
            url = f"{RELEASE_BASE}/{release}/{name}"
            tmp = path.with_suffix(path.suffix + ".part")
            try:
                urllib.request.urlretrieve(url, tmp)
            except (urllib.error.URLError, OSError) as e:
                tmp.unlink(missing_ok=True)
                raise RuntimeError(
                    f"could not download {url} ({e}). Check that the id is in catalogue.csv and that "
                    f"release {release} has been published (until it is, read a local build with "
                    f'source="data").'
                ) from None
            tmp.rename(path)
        return path

    sums = fetch("checksums.txt").read_text().splitlines()
    expected = [s.split()[0] for s in sums if s.endswith(f" {id}.zip")]
    if len(expected) != 1:
        raise ValueError(f"{id} is not in release {release}'s checksums.txt")
    zip_path = fetch(f"{id}.zip")
    if hashlib.sha256(zip_path.read_bytes()).hexdigest() != expected[0]:
        zip_path.unlink()
        raise ValueError(f"{id}.zip does not match the release's checksum; it has been deleted, so try again")
    return zip_path


def _claim_timing(data):
    """Each claim's notification and settlement time (first and last incurred row) and claim_id."""
    timing = (
        data["incurred"].sort("claim_no", "txn_time")
        .group_by("claim_no", maintain_order=True)
        .agg(
            notification_time=pl.col("txn_time").min(),
            settlement_time=pl.col("txn_time").max(),
            last_ocl=pl.col("OCL").last(),
        )
    )
    assert timing.height == data["claims"].height and (timing["last_ocl"] == 0).all()
    return (
        timing.drop("last_ocl")
        .sort("notification_time", "claim_no")
        .with_columns(claim_id=pl.int_range(1, pl.len() + 1, dtype=pl.Int64))
        .sort("claim_no")
    )


def _dollars(expr):
    """Cents to dollars, correctly rounded.

    polars divides by a constant by multiplying by its reciprocal, so pl.col(x) / 100 can be one bit
    off (117212215 / 100 gives 1172122.1500000001). numpy's division is exact to the last bit.
    """
    return expr.map_batches(lambda s: pl.Series(s.to_numpy() / 100, dtype=pl.Float64), return_dtype=pl.Float64)


def _cents(col):
    """Whole cents, the unit every sum is done in."""
    return (pl.col(col).cast(pl.Float64) * 100).round(0)


# The valuation cut ----------------------------------------------------------------------------


def cut_at_valuation(data, valuation):
    """What is known at the end of quarter `valuation`.

    Claims notified by then, and their payments and incurred rows up to then. Dropped as unknowable:
    claim_no (see claim_id), claim_size from every table, setldel and no_payment from claims,
    payment_size from payments. The claims table gains notification_time, notification_period,
    settled, and settlement_time (null while open).
    """
    v = valuation
    assert v == round(v) and v >= 1
    timing = (
        _claim_timing(data)
        .filter(pl.col("notification_time") <= v)
        .with_columns(
            notification_period=pl.col("notification_time").ceil().cast(pl.Int64),
            settled=pl.col("settlement_time") <= v,
        )
        .with_columns(settlement_time=pl.when(pl.col("settled")).then(pl.col("settlement_time")))
    )

    base = ["claim_no", "claim_id", "occurrence_period", "occurrence_time", "claim_size", "notidel",
            "setldel", "no_payment"]
    covariate_cols = [c for c in data["claims"].columns if c not in base]
    claims = (
        data["claims"].drop("claim_id", "claim_size", "setldel", "no_payment")
        .join(timing, on="claim_no")
        .select(["claim_id", "occurrence_period", "occurrence_time", "notidel", "notification_time",
                 "notification_period", "settled", "settlement_time"] + covariate_cols)
        .sort("claim_id")
    )
    payments = (
        data["payments"].filter(pl.col("payment_time") <= v)
        .drop("claim_no", "claim_size", "setldel", "payment_size")
        .sort("claim_id", "pmt_no")
    )
    incurred = (
        data["incurred"].filter(pl.col("txn_time") <= v)
        .drop("claim_no", "claim_size")
        .sort("claim_id", "txn_time")
    )
    assert payments["claim_id"].is_in(claims["claim_id"].implode()).all()
    assert set(incurred["claim_id"].unique().to_list()) == set(claims["claim_id"].to_list())
    return {"claims": claims, "payments": payments, "incurred": incurred}


# The quarterly snapshot -----------------------------------------------------------------------


def build_quarterly_snapshot(data):
    """One row per claim per quarter end, from its notification quarter to its settlement quarter.

    The claim as it stood at the end of each quarter, over its whole life. There is no valuation: the
    table runs past any valuation date, and choosing the rows to train and test on is the modeller's
    job. Every column except the last five uses only what was known at the row's quarter end, so the
    rows with quarter <= v are exactly the claims as known at valuation v. Columns:

      claim_id, occurrence_period, notification_period, quarter, dev   keys (dev = quarter -
                          occurrence_period + 1)
      occurrence_time, notification_time   when the claim occurred and was notified
      delay_report        notidel: occurrence to notification
      settled             settled by the end of this quarter (OCL is then 0)
      cumpaid, OCL, incurred   paid to date, outstanding case estimate, and their sum
      qtr_paid            paid in this quarter
      qtr_ce_change       the change in incurred over this quarter (signed; from 0 in the first
                          quarter)
      ce_direction        the direction of the quarter's change in the case estimate: 1 up, -1
                          down, 0 none (1 in the notification quarter, measured from 0)
      first_ce            the first case estimate, set at notification
      paid_ratio          cumpaid / max(incurred, 1)
      num_pmts            payments to date
      n_ce_changes        case-estimate revisions to date that changed incurred (not counting the
                          first estimate); n_ce_up raised it, n_ce_down lowered it
      delay_dev           quarter - notification_time: the claim's maturity
      staleness           quarter - the latest transaction's time
      staleness_ce        quarter - the time the case estimate was last set or revised
      time_since_last_payment  quarter - the last payment's time; before the first payment the
                          clock runs from NOTIFICATION, so it never equals the calendar date
      log1_cumpaid, log1_incurred, log1_ocl, log1_qtr_paid   log1p of cumpaid, incurred, OCL,
                          qtr_paid
      slog1_qtr_ce_change sign(qtr_ce_change) * log1p(abs(qtr_ce_change)): the signed log change
      ce_growth           log1p(incurred) - log1p(first_ce): growth since the first estimate
      the covariate columns, if any
      and the claim's future, the same on every row of a claim, for scoring and choosing
      hold-outs. Never give them to a model:
      settlement_time, settlement_period   when the claim settles (its last incurred row)
      setldel             SPLICE's settlement delay, notification to settlement
      ultimate            everything the claim pays: its final cumpaid and final incurred
      claim_size_uninflated  SPLICE's claim_size: the size drawn before any inflation

    The changes in the case estimate (ce_direction, n_ce_*) are read from incurred.csv's own
    incurred column, which a payment never moves. incurred here is paid + OCL in whole cents, so
    qtr_ce_change can be a cent or two off zero in a quarter with only payments. Calendar quarter
    and occurrence period are keys; a model given them learns a trend it must extrapolate.
    """
    by = "claim_id"

    txn = (
        data["incurred"]
        .sort("claim_id", "txn_time")
        .select("claim_id", "txn_time", "txn_type", ocl_cents=_cents("OCL"), csv_cents=_cents("incurred"))
        .with_columns(
            first_row=pl.int_range(pl.len()).over(by) == 0,
            is_payment=pl.col("txn_type").str.contains("P", literal=True),
            is_m=pl.col("txn_type").str.contains("M", literal=True),
        )
        .with_columns(
            is_revision=pl.col("first_row") | pl.col("is_m"),
            num_pmts=pl.col("is_payment").cast(pl.Int64).cum_sum().over(by),
            ce_move=pl.when(pl.col("first_row")).then(0.0)
            .otherwise(pl.col("csv_cents") - pl.col("csv_cents").shift(1, fill_value=0.0).over(by)),
        )
    )
    assert (txn.filter(~pl.col("is_revision"))["ce_move"] == 0).all()

    pay = (
        data["payments"]
        .sort("claim_id", "pmt_no")
        .select("claim_id", "pmt_no", "payment_time", cum_cents=_cents("payment_inflated").cum_sum().over(by))
    )
    assert (pay["pmt_no"] == pay.select(pl.int_range(1, pl.len() + 1).over(by))[:, 0]).all()
    txn = txn.join(
        pay.rename({"pmt_no": "num_pmts", "cum_cents": "cumpaid_cents", "payment_time": "pmt_time"}),
        on=["claim_id", "num_pmts"], how="left", maintain_order="left",
    ).with_columns(
        cumpaid_cents=pl.when(pl.col("num_pmts") == 0).then(0.0).otherwise(pl.col("cumpaid_cents"))
    )
    check = txn.filter(pl.col("is_payment"))
    assert (check["pmt_time"] == check["txn_time"]).all()

    txn = (
        txn.with_columns(incurred_cents=pl.col("cumpaid_cents") + pl.col("ocl_cents"))
        .with_columns(
            last_payment_time=pl.when(pl.col("is_payment")).then(pl.col("txn_time")).forward_fill().over(by),
            last_revision_time=pl.when(pl.col("is_revision")).then(pl.col("txn_time")).forward_fill().over(by),
            n_ce_up=(pl.col("ce_move") > 0).cast(pl.Int64).cum_sum().over(by),
            n_ce_down=(pl.col("ce_move") < 0).cast(pl.Int64).cum_sum().over(by),
            first_ce_cents=pl.col("incurred_cents").first().over(by),
            row_time=pl.col("txn_time"),
        )
    )
    ultimate = pay.group_by("claim_id").agg(ultimate_cents=pl.col("cum_cents").last())

    # The quarter ends, and the latest row at or before each
    claims = (
        data["claims"]
        .join(_claim_timing(data).select("claim_no", "notification_time", "settlement_time"), on="claim_no")
        .join(ultimate, on="claim_id", how="left")
        .with_columns(
            pl.col("ultimate_cents").fill_null(0.0),
            notification_period=pl.col("notification_time").ceil().cast(pl.Int64),
            settlement_period=pl.col("settlement_time").ceil().cast(pl.Int64),
        )
    )
    grid = (
        claims.select("claim_id", quarter=pl.int_ranges("notification_period", pl.col("settlement_period") + 1))
        .explode("quarter")
        .with_columns(pl.col("quarter").cast(pl.Int64))
        .with_columns(row_time=pl.col("quarter").cast(pl.Float64))
    )
    # Both sides are sorted on row_time, so sorted within every claim; polars cannot check that
    # itself when `by` is given, and would warn on every call.
    dt = grid.sort("row_time").join_asof(
        txn.sort("row_time"), on="row_time", by="claim_id", strategy="backward", check_sortedness=False)
    assert dt.height == grid.height and dt["txn_time"].null_count() == 0
    dt = dt.join(claims, on="claim_id").sort("claim_id", "quarter")
    # A claim's last row is its settlement: paid in full, nothing outstanding
    last = dt.group_by(by, maintain_order=True).last()
    assert (last["ocl_cents"] == 0).all() and (last["incurred_cents"] == last["ultimate_cents"]).all()

    covariate_cols = [c for c in data["claims"].columns if c not in (
        "claim_no", "claim_id", "occurrence_period", "occurrence_time", "claim_size", "notidel",
        "setldel", "no_payment")]
    q = pl.col("quarter")
    out = dt.select(
        "claim_id",
        "occurrence_period",
        "notification_period",
        "quarter",
        dev=q - pl.col("occurrence_period") + 1,
        occurrence_time="occurrence_time",
        notification_time="notification_time",
        delay_report="notidel",
        settled=pl.col("settlement_time") <= q,
        cumpaid=_dollars(pl.col("cumpaid_cents")),
        OCL=_dollars(pl.col("ocl_cents")),
        incurred=_dollars(pl.col("incurred_cents")),
        qtr_paid=_dollars((pl.col("cumpaid_cents") - pl.col("cumpaid_cents").shift(1, fill_value=0.0).over(by))),
        qtr_ce_change=_dollars((pl.col("incurred_cents") - pl.col("incurred_cents").shift(1, fill_value=0.0).over(by))),
        ce_direction=(pl.col("csv_cents") - pl.col("csv_cents").shift(1, fill_value=0.0).over(by)).sign().cast(pl.Int64),
        first_ce=_dollars(pl.col("first_ce_cents")),
        paid_ratio=_dollars(pl.col("cumpaid_cents")) / pl.max_horizontal(_dollars(pl.col("incurred_cents")), pl.lit(1.0)),
        num_pmts="num_pmts",
        n_ce_changes=pl.col("n_ce_up") + pl.col("n_ce_down"),
        n_ce_up="n_ce_up",
        n_ce_down="n_ce_down",
        delay_dev=q - pl.col("notification_time"),
        staleness=q - pl.col("txn_time"),
        staleness_ce=q - pl.col("last_revision_time"),
        time_since_last_payment=q - pl.coalesce("last_payment_time", "notification_time"),
    ).with_columns(
        log1_cumpaid=pl.col("cumpaid").log1p(),
        log1_incurred=pl.col("incurred").log1p(),
        log1_ocl=pl.col("OCL").log1p(),
        log1_qtr_paid=pl.col("qtr_paid").log1p(),
        slog1_qtr_ce_change=pl.col("qtr_ce_change").sign() * pl.col("qtr_ce_change").abs().log1p(),
        ce_growth=pl.col("incurred").log1p() - pl.col("first_ce").log1p(),
    )
    # Covariates, then the future. (Positional columns in select() come before named ones, so they
    # are added separately to keep R's column order.)
    if covariate_cols:
        out = out.hstack(dt.select(covariate_cols))
    return out.hstack(dt.select(
        "settlement_time",
        "settlement_period",
        "setldel",
        ultimate=_dollars(pl.col("ultimate_cents")),
        claim_size_uninflated="claim_size",
    ))


# Triangles ------------------------------------------------------------------------------------


def build_triangle(data, valuation, type="paid"):
    """A paid or incurred triangle at the valuation, in long form.

    One row per occurrence quarter (1..valuation) and development quarter (1..valuation -
    occurrence_period + 1): occurrence_period, dev, incremental, cumulative. Every cell is present.
    paid: payment_inflated by occurrence and payment quarter. incurred: paid + OCL at each quarter
    end over the claims reported by then; a settled claim stays in at its final paid amount.
    """
    v = int(valuation)
    if type == "paid":
        cut = cut_at_valuation(data, valuation)
        moves = (
            cut["payments"]
            .select("occurrence_period", quarter="payment_period", cents=_cents("payment_inflated"))
            .group_by("occurrence_period", "quarter").agg(pl.col("cents").sum())
        )
    elif type == "incurred":
        moves = (
            build_quarterly_snapshot(data)
            .filter(pl.col("quarter") <= v)
            .with_columns(c=_cents("incurred"))
            .with_columns(cents=pl.col("c") - pl.col("c").shift(1, fill_value=0.0).over("claim_id"))
            .group_by("occurrence_period", "quarter").agg(pl.col("cents").sum())
        )
    else:
        raise ValueError('type must be "paid" or "incurred"')
    moves = moves.with_columns(dev=pl.col("quarter") - pl.col("occurrence_period") + 1)

    grid = (
        pl.DataFrame({"occurrence_period": pl.int_range(1, v + 1, eager=True, dtype=pl.Int64)})
        .join(pl.DataFrame({"dev": pl.int_range(1, v + 1, eager=True, dtype=pl.Int64)}), how="cross")
        .filter(pl.col("occurrence_period") + pl.col("dev") - 1 <= v)
    )
    tri = (
        grid.join(moves.select("occurrence_period", "dev", "cents"), on=["occurrence_period", "dev"], how="left")
        .with_columns(pl.col("cents").fill_null(0.0))
        .sort("occurrence_period", "dev")
    )
    assert tri.height == grid.height
    return tri.select(
        "occurrence_period",
        "dev",
        incremental=_dollars(pl.col("cents")),
        cumulative=_dollars(pl.col("cents").cum_sum().over("occurrence_period")),
    )


# The answer -----------------------------------------------------------------------------------


def actual_outstanding(data, valuation, by="occurrence"):
    """What actually happened after the valuation: the one function that reads past it.

    by="occurrence": one row per occurrence quarter 1..valuation: n_reported, n_unreported,
    paid_to_date, case_estimate, outstanding_reported, outstanding_unreported, outstanding, ultimate.
    by="claim": one row per claim reported by the valuation: claim_id, occurrence_period, settled,
    paid_to_date, case_estimate, outstanding, ultimate. Claims occurring after the valuation are left
    out. paid_to_date + outstanding = ultimate exactly.
    """
    v = valuation
    claims = (
        data["claims"].filter(pl.col("occurrence_period") <= v).select("claim_no", "occurrence_period")
        .join(_claim_timing(data), on="claim_no")
        .with_columns(reported=pl.col("notification_time") <= v)
    )
    per_claim = (
        data["payments"].select("claim_no", "payment_time", cents=_cents("payment_inflated"))
        .join(claims.select("claim_no"), on="claim_no")
        .group_by("claim_no")
        .agg(
            paid_cents=pl.when(pl.col("payment_time") <= v).then(pl.col("cents")).otherwise(0.0).sum(),
            future_cents=pl.when(pl.col("payment_time") > v).then(pl.col("cents")).otherwise(0.0).sum(),
        )
    )
    ocl = (
        data["incurred"].filter(pl.col("txn_time") <= v).sort("claim_no", "txn_time")
        .group_by("claim_no").agg(pl.col("OCL").last())
        .select("claim_no", ocl_cents=_cents("OCL"))
    )
    claims = (
        claims.join(per_claim, on="claim_no", how="left").join(ocl, on="claim_no", how="left")
        .with_columns(pl.col("paid_cents", "future_cents", "ocl_cents").fill_null(0.0))
    )

    if by == "claim":
        return (
            claims.filter(pl.col("reported")).sort("claim_id")
            .select(
                "claim_id",
                "occurrence_period",
                settled=pl.col("settlement_time") <= v,
                paid_to_date=_dollars(pl.col("paid_cents")),
                case_estimate=_dollars(pl.col("ocl_cents")),
                outstanding=_dollars(pl.col("future_cents")),
                ultimate=_dollars((pl.col("paid_cents") + pl.col("future_cents"))),
            )
        )
    if by != "occurrence":
        raise ValueError('by must be "occurrence" or "claim"')

    agg = claims.group_by("occurrence_period").agg(
        n_reported=pl.col("reported").sum().cast(pl.Int64),
        n_unreported=(~pl.col("reported")).sum().cast(pl.Int64),
        paid_cents=pl.col("paid_cents").sum(),
        ocl_cents=pl.col("ocl_cents").sum(),
        out_rep_cents=pl.when(pl.col("reported")).then(pl.col("future_cents")).otherwise(0.0).sum(),
        out_unrep_cents=pl.when(~pl.col("reported")).then(pl.col("future_cents")).otherwise(0.0).sum(),
    )
    out = (
        pl.DataFrame({"occurrence_period": pl.int_range(1, int(v) + 1, eager=True, dtype=pl.Int64)})
        .join(agg, on="occurrence_period", how="left")
        .with_columns(pl.all().exclude("occurrence_period").fill_null(0))
        .sort("occurrence_period")
    )
    return out.select(
        "occurrence_period",
        "n_reported",
        "n_unreported",
        paid_to_date=_dollars(pl.col("paid_cents")),
        case_estimate=_dollars(pl.col("ocl_cents")),
        outstanding_reported=_dollars(pl.col("out_rep_cents")),
        outstanding_unreported=_dollars(pl.col("out_unrep_cents")),
        outstanding=_dollars((pl.col("out_rep_cents") + pl.col("out_unrep_cents"))),
        ultimate=_dollars((pl.col("paid_cents") + pl.col("out_rep_cents") + pl.col("out_unrep_cents"))),
    )
