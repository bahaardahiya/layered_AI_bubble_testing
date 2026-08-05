# PSY/BSADF bubble detection — AI-exposed equity layers

Recursive right-tailed unit root (PSY/BSADF/GSADF) bubble testing on three
layers of AI-exposed equities' price-to-sales ratios, plus a validation
run on the NASDAQ-100. All econometrics are done by the
[`exuber`](https://cran.r-project.org/package=exuber) R package
(Vasilopoulos, Pavlidis, Martínez-García & Spavound) — this repo contains
no hand-rolled BSADF/GSADF math, only data prep, orchestration, and
plotting around `exuber::radf()`, `radf_wb_cv()`, and `datestamp()`.

## tl;dr — run it

```r
Rscript scripts/00_install_packages.R   # one-time
Rscript scripts/run_all.R               # data prep -> validation -> layers
```

Or run each stage by hand, in order:

```r
Rscript R/01_data_prep.R          # xlsx -> data/processed/monthly_panel.csv
Rscript scripts/run_validation.R  # Nasdaq-100 validation (see caveat below)
Rscript scripts/run_pipeline.R    # Layers 1-3: tables + faceted plots
```

Each script is independently runnable (each sources `R/01_data_prep.R`
itself), so you don't have to run `run_all.R` to get any one stage.

Full run takes about a minute on a laptop (2000 wild-bootstrap
replications x 16 series).

## Project layout

```
R/
  01_data_prep.R     Parses the raw workbook into one tidy long monthly panel.
  02_bsadf_test.R     Runs exuber (radf / radf_wb_cv / datestamp) per series.
  03_plotting.R       PSY-paper-style faceted plots (series + shaded episodes).
scripts/
  00_install_packages.R   Installs exuber + dependencies from CRAN.
  run_validation.R        Nasdaq-100 validation (run this first).
  run_pipeline.R          Layers 1-3 (run after validation).
  run_all.R                Runs the three stages above in order.
data/
  raw/                Original workbook, unmodified.
  processed/          monthly_panel.csv — tidy long panel, all layers.
output/
  tables/psy_bsadf_results.csv   One tidy CSV: test statistics + episode dates.
  figures/*.png                  Faceted plots, one per layer, + validation plot.
  validation/                    Nasdaq-100 validation tables.
```

## Data

Source: `data/raw/AI_Layered_Price_to_Sales_20102026.xlsx` (Bloomberg
`PX_TO_SALES_RATIO` field, monthly, end-of-month observations). Four
sheets:

| Sheet | Layer | Tickers |
|---|---|---|
| Semis and Hardware | Layer 1 | NVDA, AVGO, AMD, ASML, 2330 TT |
| Hyperscalers | Layer 2 | MSFT, GOOGL, AMZN, ORCL, META |
| Application | Layer 3 | ADBE, CRM, NOW, PLTR, SNOW |
| Nasdaq 100 | Validation | NDX Index |

The data was already monthly end-of-month when supplied; `R/01_data_prep.R`
still resamples explicitly (keeps the last observation per calendar month)
so the pipeline is correct if it's ever pointed at weekly/daily input.

**Uneven start dates are expected and handled per series, not dropped.**
META's P/S ratio starts May 2012 (pre-IPO months are `#N/A N/A` in the
source and are dropped, not zero-filled). Layer 3 firms all nominally
start January 2020, but PLTR's P/S ratio doesn't populate until June 2021
and SNOW's until April 2021 (Bloomberg fundamentals lag after their
2020 IPOs) — again dropped, not imputed. Every series is tested from its
own first valid observation, with its own `T`, its own PSY minimum window,
and its own minimum episode duration — never padded or aligned to a common
start date. See the `n_obs` column in `output/tables/psy_bsadf_results.csv`
for the exact `T` used per series.

## Methodology

For each series independently (sample length `T` varies by series):

- **Minimum window**: `r0 = (0.01 + 1.8/sqrt(T)) * T`, via
  `exuber::psy_minw()` — the standard PSY (2015) rule, computed on that
  series' own `T`.
- **Test statistics**: `exuber::radf()` computes ADF, SADF and GSADF, plus
  the BADF/BSADF sequences, via the package's recursive least-squares
  implementation (no lags added; `lag = 0`).
- **Critical values**: `exuber::radf_wb_cv()`, the Harvey, Leybourne,
  Sollis & Taylor (2016) wild bootstrap, **2000 replications**, at
  90/95/99%. A fixed seed is derived from each series' name so runs are
  reproducible.
- **Minimum episode duration**: `floor(log(T))` months. `exuber` ships a
  `psy_ds()` helper for this but it *rounds*; we use `floor()` to match
  the original PSY (2015) definition and the literal "log(T)" spec, so
  the value in this repo can differ from `psy_ds(T)` by at most 1 month.
- **Date-stamping**: `exuber::datestamp()`, called with
  `nonrejected = TRUE` so a series that never rejects the null still
  returns (zero episode rows) instead of the function erroring out. Two
  episode sets are produced per series — at the 90% and the 95%
  wild-bootstrap BSADF critical value — both are in the output CSV; plots
  shade the 95% set.

One wrinkle worth knowing about the output: a series can show a
date-stamped BSADF episode (`episode_start`/`episode_end` populated) even
when its overall `reject_95` is `FALSE`. This isn't a bug — GSADF (a
supremum test) and the pointwise BSADF-vs-BSADF-critical-value comparison
used for date-stamping are different, and the latter is a locally more
powerful test. It's the same behaviour the `exuber` package itself
documents for `datestamp()`.

The `episode_gsadf_nonrejected_at_95pct` column in the results CSV is
`exuber`'s own internal diagnostic gate (fixed at the 95% *GSADF*
threshold), separate from `episode_sig_lvl` (which is the BSADF threshold
used for that specific episode row).

## Validation (run first, per spec)

**Data caveat:** the workbook has no raw/adjusted NASDAQ-100 *price*
series — the "Nasdaq 100" sheet is a Price-to-Sales ratio for NDX Index,
same as every other sheet. This was flagged to and confirmed with the
user before building the pipeline: the validation below tests NDX
**price-to-sales**, not the price index the original brief named.

Benchmark, as supplied by the user from Basele, Phillips & Shi (2025),
*"Speculative Bubbles in the Recent AI Boom: Nasdaq and the Magnificent
Seven"* (Cowles Foundation Discussion Paper 2430 / JTSA 2025):

| | This pipeline (NDX price-to-sales, 2000 reps) | Paper (as supplied) |
|---|---|---|
| Explosive episode | **none at 95%** (full sample GSADF = 1.24, below even the 90% critical value of 2.76) | Jan 2017 – Nov 2021 |
| GSADF, Dec 2022 – Jan 2025 subsample | **0.223** | **2.9** |

This is a material, non-marginal gap — reported to the user rather than
silently proceeding. The most likely explanation is a construct mismatch
rather than a pipeline defect: price-to-sales is price scaled by revenue,
and NASDAQ-100 constituent revenue also grew substantially over
2017–2021, which mechanically damps exactly the super-linear
right-tail-of-price dynamics GSADF looks for. The paper's own methodology
note (per its abstract) uses "the ratio of stock price to the market
index, similar to... price-to-dividend ratios" — plausibly a different
scaling than trailing sales. The full paper PDF was not accessible from
this environment to confirm the exact series, so this remains an informed
guess, not a verified explanation.

**Decision (confirmed with the user):** proceed with price-to-sales for
Layers 1–3 despite the gap, on the understanding that P/S is a
structurally different — and more muted — signal than whatever series the
paper benchmarked against. Layer 1–3 results should be read as "does the
AI-exposed layer's valuation *multiple* show PSY-detectable explosive
behaviour," not as a replication of the paper's price-based findings.

Validation output: `output/validation/ndx_full_sample_stats.csv`,
`ndx_full_sample_episodes.csv`, `ndx_subsample_stats.csv`,
`output/figures/validation_nasdaq100.png`.

## Output

**`output/tables/psy_bsadf_results.csv`** — one tidy CSV, all layers. One
row per (series × episode), or one row per series if it has no episode at
either significance level (episode columns `NA` in that case).

| column | meaning |
|---|---|
| `layer`, `series` | e.g. "Layer 1 - Semis & Hardware", "NVDA" |
| `n_obs`, `minw`, `min_duration_months` | that series' `T`, PSY window, and episode-duration floor |
| `gsadf` | GSADF statistic |
| `cv_90`, `cv_95`, `cv_99` | wild-bootstrap critical values |
| `reject_90`, `reject_95`, `reject_99` | `gsadf > cv_*` |
| `episode_sig_lvl` | 90 or 95 — which BSADF critical value produced this episode row |
| `episode_start`, `episode_peak`, `episode_end` | BSADF-dated origination, peak, termination |
| `episode_duration_months` | in months, always ≥ `min_duration_months` |
| `episode_signal` | "positive"/"negative" price move over the episode (from `exuber`) |
| `episode_ongoing` | `TRUE` if the episode had not terminated by the last observation |
| `episode_gsadf_nonrejected_at_95pct` | see methodology note above |

**`output/figures/layer{1,2,3}_*.png`** — one faceted plot per layer, each
panel a ticker's price-to-sales ratio with 95%-significance BSADF
episodes shaded, PSY-paper style. Built directly from `datestamp()`
output (`R/03_plotting.R`), not from `exuber::autoplot()` (which plots
the BSADF-vs-critical-value diagnostic, not the underlying series — kept
available for anyone who wants that view, just not used here since the
spec asked for the series itself with shading).

**`output/validation/`** — Nasdaq-100 validation tables (see above).

No narrative or interpretation is included in the CSVs or plots — they
are exactly what `exuber` returned, reshaped for tidiness.

## Requirements

R ≥ 4.1. Packages: `exuber`, `readxl`, `dplyr`, `tidyr`, `purrr`,
`tibble`, `lubridate`, `ggplot2` — all on CRAN, installed by
`scripts/00_install_packages.R`. Built and verified against `exuber`
1.1.0.

## Reproducibility notes

- The wild bootstrap is seeded per series (`R/02_bsadf_test.R`,
  `seed_fn`), so re-running `run_pipeline.R` reproduces the same numbers
  bit-for-bit given the same `exuber` version.
- `data/processed/monthly_panel.csv` is regenerated by every script that
  needs it (each stage sources `R/01_data_prep.R` itself, by design, so
  any stage can be run standalone) — don't hand-edit it, edit the xlsx or
  `R/01_data_prep.R` instead.
