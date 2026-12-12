# Changelog

Each release is a tag with the data sets attached as zips. Old releases stay as they were, so a
study can name the release it used.

- **Before v1.0** (v0.1, v0.2, ...): drafts for feedback. Any of them may change data sets,
  helpers or documentation; the entry says what changed.
- **Major version** (v2.0, from v1.0 on): any change to a published CSV. The entry says which data
  sets changed and why.
- **Minor version** (v1.1): data sets added, or changes to the helpers, code or documentation that
  leave every published CSV identical.

## v0.1 (2026-12-12)

The first release: a draft, published for feedback. The data sets, helpers and documentation may
change before v1.0.

- 19 data sets in six groups (A core, B three covariates, C one covariate, D small, E seeds, F
  economic inflation), listed in `catalogue.csv`, simulated with SPLICE 1.1.2 and SynthETIC 1.1.2
  under R 4.5.3. Each zip holds `claims.csv`, `payments.csv`, `incurred.csv` and `metadata.json`;
  money is rounded to the cent and other numbers to 6 decimal places. `checksums.txt` holds each
  zip's SHA-256.
- `simulate.R` and `build_catalogue.R`, and `R/splice_functions.R` with `simulate_splice()`, which
  can switch economic inflation off while keeping superimposed inflation and can use a single
  covariate.
- Helpers in R (`R/reserving_functions.R`), pandas and polars (`python/`): read a data set, cut it
  at a valuation date for training, build a quarterly snapshot of each claim to settlement with
  claim-history features and its future for hold-outs, build paid and incurred triangles, and give
  the actual outstanding. `checks_helpers.R` requires the three to agree exactly.
- The website, <https://mlrwp.github.io/mlrwp-splice/>.
- An Agent Skill for AI assistants, `skills/mlrwp-splice/`, also attached to the release as
  `mlrwp-splice.zip`.
