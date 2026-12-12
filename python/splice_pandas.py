"""Read a SPLICE data set from mlrwp-splice and turn it into reserving data, with pandas.

The same functions as R/reserving_functions.R and python/splice_polars.py, which give identical
results (checks_helpers.R). Copy this one file into a project; it needs pandas and numpy only.

    from splice_pandas import (read_splice, cut_at_valuation, build_quarterly_snapshot, build_triangle,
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

import numpy as np
import pandas as pd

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
            name: pd.read_csv(z.open(f"{name}.csv"))  # pandas 3 parses floats exactly by default
            for name in ("claims", "payments", "incurred")
        }

    timing = _claim_timing(data)
    for name in data:
        df = timing[["claim_no", "claim_id"]].merge(data[name], on="claim_no")
        data[name] = df[["claim_id"] + [c for c in df.columns if c != "claim_id"]]
    data["claims"] = data["claims"].sort_values("claim_no", ignore_index=True)
    data["payments"] = data["payments"].sort_values(["claim_no", "pmt_no"], ignore_index=True)
    data["incurred"] = data["incurred"].sort_values(["claim_no", "txn_time"], ignore_index=True)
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
    inc = data["incurred"].sort_values(["claim_no", "txn_time"])
    g = inc.groupby("claim_no", sort=True)
    timing = pd.DataFrame({
        "notification_time": g["txn_time"].min(),
        "settlement_time": g["txn_time"].max(),
        "last_ocl": g["OCL"].last(),
    }).reset_index()
    assert len(timing) == len(data["claims"]) and (timing["last_ocl"] == 0).all()
    timing = timing.drop(columns="last_ocl")
    timing = timing.sort_values(["notification_time", "claim_no"], ignore_index=True)
    timing["claim_id"] = np.arange(1, len(timing) + 1)
    return timing.sort_values("claim_no", ignore_index=True)


def _cents(x):
    """Whole cents, the unit every sum is done in."""
    return np.round(np.asarray(x, dtype=float) * 100)


# The valuation cut ----------------------------------------------------------------------------


def cut_at_valuation(data, valuation):
    """What is known at the end of quarter `valuation`.

    Claims notified by then, and their payments and incurred rows up to then. Dropped as unknowable:
    claim_no (see claim_id), claim_size from every table, setldel and no_payment from claims,
    payment_size from payments. The claims table gains notification_time, notification_period,
    settled, and settlement_time (NaN while open).
    """
    v = valuation
    assert v == round(v) and v >= 1
    timing = _claim_timing(data)
    timing = timing[timing["notification_time"] <= v].copy()
    timing["notification_period"] = np.ceil(timing["notification_time"]).astype("int64")
    timing["settled"] = timing["settlement_time"] <= v
    timing.loc[~timing["settled"], "settlement_time"] = np.nan

    base = ["claim_no", "claim_id", "occurrence_period", "occurrence_time", "claim_size", "notidel",
            "setldel", "no_payment"]
    covariate_cols = [c for c in data["claims"].columns if c not in base]
    claims = data["claims"].drop(columns=["claim_id", "claim_size", "setldel", "no_payment"]).merge(
        timing, on="claim_no")
    claims = claims[["claim_id", "occurrence_period", "occurrence_time", "notidel", "notification_time",
                     "notification_period", "settled", "settlement_time"] + covariate_cols]
    claims = claims.sort_values("claim_id", ignore_index=True)

    pay = data["payments"]
    payments = pay[pay["payment_time"] <= v].drop(columns=["claim_no", "claim_size", "setldel", "payment_size"])
    payments = payments.sort_values(["claim_id", "pmt_no"], ignore_index=True)
    inc = data["incurred"]
    incurred = inc[inc["txn_time"] <= v].drop(columns=["claim_no", "claim_size"])
    incurred = incurred.sort_values(["claim_id", "txn_time"], ignore_index=True)
    assert payments["claim_id"].isin(claims["claim_id"]).all()
    assert set(incurred["claim_id"]) == set(claims["claim_id"])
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
    inc = data["incurred"].sort_values(["claim_id", "txn_time"], ignore_index=True)
    txn = inc[["claim_id", "txn_time", "txn_type"]].copy()
    txn["ocl_cents"] = _cents(inc["OCL"])
    txn["csv_cents"] = _cents(inc["incurred"])
    g = txn.groupby("claim_id", sort=False)
    first_row = g.cumcount() == 0
    txn["is_payment"] = txn["txn_type"].str.contains("P", regex=False)
    txn["is_revision"] = first_row | txn["txn_type"].str.contains("M", regex=False)
    txn["ce_move"] = (txn["csv_cents"] - g["csv_cents"].shift(fill_value=0.0)).where(~first_row, 0.0)
    assert (txn.loc[~txn["is_revision"], "ce_move"] == 0).all()
    txn["num_pmts"] = txn.groupby("claim_id", sort=False)["is_payment"].cumsum().astype("int64")

    pay_src = data["payments"].sort_values(["claim_id", "pmt_no"], ignore_index=True)
    pay = pay_src[["claim_id", "pmt_no", "payment_time"]].copy()
    pay["cum_cents"] = pd.Series(_cents(pay_src["payment_inflated"])).groupby(pay["claim_id"]).cumsum()
    assert (pay["pmt_no"] == pay.groupby("claim_id").cumcount() + 1).all()
    txn = txn.merge(
        pay.rename(columns={"pmt_no": "num_pmts", "cum_cents": "cumpaid_cents", "payment_time": "pmt_time"}),
        on=["claim_id", "num_pmts"], how="left")
    txn.loc[txn["num_pmts"] == 0, "cumpaid_cents"] = 0.0
    assert (txn.loc[txn["is_payment"], "pmt_time"] == txn.loc[txn["is_payment"], "txn_time"]).all()

    txn["incurred_cents"] = txn["cumpaid_cents"] + txn["ocl_cents"]
    by = txn["claim_id"]
    txn["last_payment_time"] = txn["txn_time"].where(txn["is_payment"]).groupby(by).ffill()
    txn["last_revision_time"] = txn["txn_time"].where(txn["is_revision"]).groupby(by).ffill()
    txn["n_ce_up"] = (txn["ce_move"] > 0).groupby(by).cumsum().astype("int64")
    txn["n_ce_down"] = (txn["ce_move"] < 0).groupby(by).cumsum().astype("int64")
    txn["first_ce_cents"] = txn.groupby("claim_id", sort=False)["incurred_cents"].transform("first")
    ultimate = (pay.groupby("claim_id", as_index=False)["cum_cents"].last()
                .rename(columns={"cum_cents": "ultimate_cents"}))

    # The quarter ends, and the latest row at or before each
    timing = _claim_timing(data)[["claim_no", "notification_time", "settlement_time"]]
    claims = data["claims"].merge(timing, on="claim_no").merge(ultimate, on="claim_id", how="left")
    claims["ultimate_cents"] = claims["ultimate_cents"].fillna(0.0)
    claims["notification_period"] = np.ceil(claims["notification_time"]).astype("int64")
    claims["settlement_period"] = np.ceil(claims["settlement_time"]).astype("int64")
    n = claims["settlement_period"].to_numpy() - claims["notification_period"].to_numpy() + 1
    grid = pd.DataFrame({"claim_id": np.repeat(claims["claim_id"].to_numpy(), n)})
    start = np.repeat(claims["notification_period"].to_numpy(), n)
    grid["quarter"] = start + grid.groupby("claim_id").cumcount().to_numpy()
    grid["row_time"] = grid["quarter"].astype(float)
    txn["row_time"] = txn["txn_time"]
    dt = pd.merge_asof(
        grid.sort_values("row_time"), txn.sort_values("row_time"),
        on="row_time", by="claim_id", direction="backward", allow_exact_matches=True)
    assert len(dt) == len(grid) and dt["txn_time"].notna().all()
    dt = dt.merge(claims, on="claim_id").sort_values(["claim_id", "quarter"], ignore_index=True)

    g = dt.groupby("claim_id", sort=False)
    qtr_paid_cents = dt["cumpaid_cents"] - g["cumpaid_cents"].shift(fill_value=0.0)
    qtr_ce_change_cents = dt["incurred_cents"] - g["incurred_cents"].shift(fill_value=0.0)
    qtr_csv_change = dt["csv_cents"] - g["csv_cents"].shift(fill_value=0.0)
    # A claim's last row is its settlement: paid in full, nothing outstanding
    last = g.tail(1)
    assert (last["ocl_cents"] == 0).all() and (last["incurred_cents"] == last["ultimate_cents"]).all()

    covariate_cols = [c for c in data["claims"].columns if c not in (
        "claim_no", "claim_id", "occurrence_period", "occurrence_time", "claim_size", "notidel",
        "setldel", "no_payment")]
    quarter = dt["quarter"]
    out = pd.DataFrame({
        "claim_id": dt["claim_id"],
        "occurrence_period": dt["occurrence_period"],
        "notification_period": dt["notification_period"],
        "quarter": quarter,
        "dev": quarter - dt["occurrence_period"] + 1,
        "occurrence_time": dt["occurrence_time"],
        "notification_time": dt["notification_time"],
        "delay_report": dt["notidel"],
        "settled": dt["settlement_time"] <= quarter,
        "cumpaid": dt["cumpaid_cents"] / 100,
        "OCL": dt["ocl_cents"] / 100,
        "incurred": dt["incurred_cents"] / 100,
        "qtr_paid": qtr_paid_cents / 100,
        "qtr_ce_change": qtr_ce_change_cents / 100,
        "ce_direction": np.sign(qtr_csv_change).astype("int64"),
        "first_ce": dt["first_ce_cents"] / 100,
        "paid_ratio": (dt["cumpaid_cents"] / 100) / np.maximum(dt["incurred_cents"] / 100, 1),
        "num_pmts": dt["num_pmts"],
        "n_ce_changes": dt["n_ce_up"] + dt["n_ce_down"],
        "n_ce_up": dt["n_ce_up"],
        "n_ce_down": dt["n_ce_down"],
        "delay_dev": quarter - dt["notification_time"],
        "staleness": quarter - dt["txn_time"],
        "staleness_ce": quarter - dt["last_revision_time"],
        "time_since_last_payment": quarter - dt["last_payment_time"].fillna(dt["notification_time"]),
    })
    out["log1_cumpaid"] = np.log1p(out["cumpaid"])
    out["log1_incurred"] = np.log1p(out["incurred"])
    out["log1_ocl"] = np.log1p(out["OCL"])
    out["log1_qtr_paid"] = np.log1p(out["qtr_paid"])
    out["slog1_qtr_ce_change"] = np.sign(out["qtr_ce_change"]) * np.log1p(np.abs(out["qtr_ce_change"]))
    out["ce_growth"] = np.log1p(out["incurred"]) - np.log1p(out["first_ce"])
    for c in covariate_cols:
        out[c] = dt[c]
    out["settlement_time"] = dt["settlement_time"]
    out["settlement_period"] = dt["settlement_period"]
    out["setldel"] = dt["setldel"]
    out["ultimate"] = dt["ultimate_cents"] / 100
    out["claim_size_uninflated"] = dt["claim_size"]
    return out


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
        pay = cut["payments"]
        moves = (pd.DataFrame({"occurrence_period": pay["occurrence_period"], "quarter": pay["payment_period"],
                               "cents": _cents(pay["payment_inflated"])})
                 .groupby(["occurrence_period", "quarter"], as_index=False)["cents"].sum())
    elif type == "incurred":
        q = build_quarterly_snapshot(data)
        q = q[q["quarter"] <= v].reset_index(drop=True)
        c = pd.Series(_cents(q["incurred"]))
        q = q.assign(cents=c - c.groupby(q["claim_id"]).shift(fill_value=0.0))
        moves = q.groupby(["occurrence_period", "quarter"], as_index=False)["cents"].sum()
    else:
        raise ValueError('type must be "paid" or "incurred"')
    moves["dev"] = moves["quarter"] - moves["occurrence_period"] + 1

    occ, dev = np.meshgrid(np.arange(1, v + 1), np.arange(1, v + 1), indexing="ij")
    grid = pd.DataFrame({"occurrence_period": occ.ravel(), "dev": dev.ravel()})
    grid = grid[grid["occurrence_period"] + grid["dev"] - 1 <= v]
    tri = grid.merge(moves[["occurrence_period", "dev", "cents"]], on=["occurrence_period", "dev"], how="left")
    assert len(tri) == len(grid)
    tri["cents"] = tri["cents"].fillna(0.0)
    tri = tri.sort_values(["occurrence_period", "dev"], ignore_index=True)
    cum = tri.groupby("occurrence_period")["cents"].cumsum()
    return pd.DataFrame({
        "occurrence_period": tri["occurrence_period"].astype("int64"),
        "dev": tri["dev"].astype("int64"),
        "incremental": tri["cents"] / 100,
        "cumulative": cum / 100,
    })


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
    timing = _claim_timing(data)
    cl = data["claims"]
    claims = cl.loc[cl["occurrence_period"] <= v, ["claim_no", "occurrence_period"]].merge(timing, on="claim_no")
    claims["reported"] = claims["notification_time"] <= v

    pay = data["payments"][["claim_no", "payment_time"]].copy()
    pay["cents"] = _cents(data["payments"]["payment_inflated"])
    pay = pay.merge(claims[["claim_no"]], on="claim_no")
    pay["paid_cents"] = pay["cents"].where(pay["payment_time"] <= v, 0.0)
    pay["future_cents"] = pay["cents"].where(pay["payment_time"] > v, 0.0)
    per_claim = pay.groupby("claim_no", as_index=False)[["paid_cents", "future_cents"]].sum()
    inc = data["incurred"]
    inc = inc[inc["txn_time"] <= v].sort_values(["claim_no", "txn_time"])
    ocl = inc.groupby("claim_no", as_index=False)["OCL"].last()
    ocl["ocl_cents"] = _cents(ocl["OCL"])
    claims = claims.merge(per_claim, on="claim_no", how="left").merge(ocl[["claim_no", "ocl_cents"]], on="claim_no", how="left")
    claims[["paid_cents", "future_cents", "ocl_cents"]] = claims[["paid_cents", "future_cents", "ocl_cents"]].fillna(0.0)

    if by == "claim":
        r = claims[claims["reported"]].sort_values("claim_id", ignore_index=True)
        return pd.DataFrame({
            "claim_id": r["claim_id"],
            "occurrence_period": r["occurrence_period"],
            "settled": r["settlement_time"] <= v,
            "paid_to_date": r["paid_cents"] / 100,
            "case_estimate": r["ocl_cents"] / 100,
            "outstanding": r["future_cents"] / 100,
            "ultimate": (r["paid_cents"] + r["future_cents"]) / 100,
        })
    if by != "occurrence":
        raise ValueError('by must be "occurrence" or "claim"')

    claims["out_rep_cents"] = claims["future_cents"].where(claims["reported"], 0.0)
    claims["out_unrep_cents"] = claims["future_cents"].where(~claims["reported"], 0.0)
    claims["unreported"] = ~claims["reported"]
    agg = claims.groupby("occurrence_period", as_index=False).agg(
        n_reported=("reported", "sum"), n_unreported=("unreported", "sum"), paid_cents=("paid_cents", "sum"),
        ocl_cents=("ocl_cents", "sum"), out_rep_cents=("out_rep_cents", "sum"),
        out_unrep_cents=("out_unrep_cents", "sum"))
    out = pd.DataFrame({"occurrence_period": np.arange(1, int(v) + 1)}).merge(agg, on="occurrence_period", how="left")
    out = out.fillna(0)
    return pd.DataFrame({
        "occurrence_period": out["occurrence_period"].astype("int64"),
        "n_reported": out["n_reported"].astype("int64"),
        "n_unreported": out["n_unreported"].astype("int64"),
        "paid_to_date": out["paid_cents"] / 100,
        "case_estimate": out["ocl_cents"] / 100,
        "outstanding_reported": out["out_rep_cents"] / 100,
        "outstanding_unreported": out["out_unrep_cents"] / 100,
        "outstanding": (out["out_rep_cents"] + out["out_unrep_cents"]) / 100,
        "ultimate": (out["paid_cents"] + out["out_rep_cents"] + out["out_unrep_cents"]) / 100,
    })
