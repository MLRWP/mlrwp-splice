# What SPLICE does not do

SPLICE makes claims data with realistic features, and with features you can switch on and off. It does not make every feature of real claims data, so some questions cannot be tested on it. This page lists what is not there, so that a method is not credited (or blamed) for handling something the data never asked of it. Each item is checked against the SynthETIC and SPLICE papers (Avanzi et al. 2021 and 2023), the packages’ code, or the data sets themselves.

## Claims settle once, and every claim pays

- **No reopened claims.** Every claim settles exactly once, at its last payment, and nothing happens after. Neither paper models reopenings (the SynthETIC paper lists “claim re-openings” only as a feature of another simulator). In every data set here, each claim’s last incurred row is its only row with nothing outstanding.
- **No claims closed with nothing paid.** Every claim has at least one payment. Real portfolios often have many nil claims; here, the smallest payment in any data set is \$5.35.
- **No negative payments, recoveries, salvage or subrogation.** Every payment is positive.
- **Every claim is eventually notified.** There is no claim that is never reported.

## Claims are independent

- **No dependence between claims**: no common shocks, catastrophes or correlated claims. The dependence SPLICE builds is within a claim (between its size, delays, payments and revisions). Calendar effects exist only as the superimposed inflation of complexities 4 and 5, a fixed function of time and claim size that applies to every claim alike, not a random shock.
- **No exposure and no premium.** The expected number of claims is the same in every occurrence quarter, with no trend in frequency.
- **One claimant per claim**, and no splitting or merging of claims.
- **No policy features**: no deductibles, limits or reinsurance. Large claims are only the tail of the claim size distribution.

## Features act through claim size

- **Covariates act on claim size only.** In SynthETIC, notification and settlement delays depend on claim size and occurrence period, and the number and size of payments on claim size. So the covariates in groups B to E change a claim’s delays and payment pattern only through the size they give it: an injury severity with the same size distribution as another would develop the same way. Given a claim’s size, its covariates say nothing more about how it will develop; they are useful to a reserving model because they say something about the size.
- **The covariates have no stated meaning.** SynthETIC’s example levels (injury severity 1 to 6, claimant age bands, legal representation) come without definitions.

## Case estimates follow one set of rules

- **Case-reserving practice does not change over time.** The SPLICE paper says its reference portfolio “is not subject to time-heterogeneity in the behaviour of its incurred loss estimates”, and the same revision rules apply in every quarter. There is no strengthening or weakening of case reserves to detect.
- **Case estimates are built backwards from the amount finally paid**, so they always end at the right answer, and the revisions follow fixed rules: at most two major revisions after notification, always upward; minor revisions that tend upward early and downward late; and an estimate never below the paid to date divided by 0.95. So the case estimates are biased low in a fixed, learnable way (see [how SPLICE simulates a claim](how-splice-works.llms.md)); real case estimates can be biased either way, and the bias can change.
- **Base inflation is not anticipated.** Case estimates allow for base inflation only up to the date of each revision, never for inflation still to come.

## One kind of business

- **One line of business.** The defaults were calibrated to a single Auto Bodily Injury portfolio. The SynthETIC paper notes that its structure “depends heavily on claim closures” and “tends to be realistic for Casualty lines that do not pay claims as annuities”: it is not a model of annuity-type payments, such as income replacement.
- **Quarterly periods, 40 occurrence quarters**, and claims from those quarters only: there is no business written after quarter 40 and no run-off of earlier years.
- **Payments after development quarter 40 carry the inflation of quarter 40** (see the [traps](traps.llms.md)).

## Data quality

- **The data are clean.** No missing values, duplicated or mis-keyed transactions, backdated entries, or changes of system. Real data have all of these, and a method’s robustness to them cannot be tested here.
