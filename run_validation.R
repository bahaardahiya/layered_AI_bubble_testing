## run_validation.R
##
## Validation step (run BEFORE the layer pipeline, per spec).
##
## The workbook does not contain a raw/adjusted Nasdaq-100 PRICE index -
## the "Nasdaq 100" sheet holds only a Price-to-Sales ratio for the NDX
## Index. This was confirmed with the user, who approved substituting the
## P/S ratio series for the "adjusted price index" the original spec
## named. Every number below is therefore for NDX PRICE-TO-SALES, not
## price - keep that in mind when comparing to a price-based benchmark.
##
## Benchmark (as supplied by the user, from Basele, Phillips & Shi (2025),
## "Speculative Bubbles in the Recent AI Boom: Nasdaq and the Magnificent
## Seven"):
##   - Explosive episode dated January 2017 to November 2021.
##   - GSADF = 2.9 for the December 2022 - January 2025 subsample.
##
## This script runs the same PSY/BSADF machinery used for the three
## layers (R/02_bsadf_test.R, backed by `exuber`) on NDX price-to-sales,
## Jan 2010 - Jan 2025, and prints the result next to the benchmark. It
## does not alter or interpret the numbers.

suppressPackageStartupMessages({
  library(dplyr)
})

source("R/01_data_prep.R")
source("R/02_bsadf_test.R")
source("R/03_plotting.R")

VALIDATION_START <- as.Date("2010-01-01")
VALIDATION_END <- as.Date("2025-01-31")
SUBSAMPLE_START <- as.Date("2022-12-01")
SUBSAMPLE_END <- as.Date("2025-01-31")
NBOOT <- 2000L
SEED <- 20250805L

panel <- read.csv("data/processed/monthly_panel.csv", stringsAsFactors = FALSE)
panel$date <- as.Date(panel$date)

ndx <- panel %>%
  filter(ticker == "NDX", date >= VALIDATION_START, date <= VALIDATION_END) %>%
  arrange(date)

cat(sprintf(
  "NDX price-to-sales, %s to %s, T = %d observations\n\n",
  format(min(ndx$date)), format(max(ndx$date)), nrow(ndx)
))

## Full-sample test (Jan 2010 - Jan 2025) -------------------------------
full_res <- run_psy_bsadf(ndx$date, ndx$price_to_sales, "NDX", nboot = NBOOT, seed = SEED)

## Subsample test (Dec 2022 - Jan 2025), independently re-tested with its
## own minimum window, per the PSY(2015) per-series r0 rule -------------
ndx_sub <- ndx %>% filter(date >= SUBSAMPLE_START, date <= SUBSAMPLE_END)
sub_res <- run_psy_bsadf(ndx_sub$date, ndx_sub$price_to_sales, "NDX_subsample",
  nboot = NBOOT, seed = SEED + 1L
)

## Output ----------------------------------------------------------------
dir.create("output/validation", showWarnings = FALSE, recursive = TRUE)

write.csv(full_res$stats, "output/validation/ndx_full_sample_stats.csv", row.names = FALSE)
write.csv(full_res$episodes, "output/validation/ndx_full_sample_episodes.csv", row.names = FALSE)
write.csv(sub_res$stats, "output/validation/ndx_subsample_stats.csv", row.names = FALSE)

gg <- plot_single_series(
  ndx$date, ndx$price_to_sales, full_res$episodes,
  title = "NASDAQ 100 - Price-to-Sales ratio (validation series, substituted for price index)",
  y_lab = "Price / Sales", sig_lvl = 95
)
save_figure(gg, "validation_nasdaq100", width = 10, height = 5.5)

cat("\n================ VALIDATION: THIS PIPELINE vs. PAPER ================\n\n")

cat("Full sample: Jan 2010 - Jan 2025, NDX price-to-sales\n")
print(full_res$stats %>% select(n_obs, minw, min_duration_months, gsadf, cv_90, cv_95, cv_99, reject_90, reject_95))

cat("\nBSADF-dated explosive episodes (95% wild-bootstrap critical value):\n")
print(full_res$episodes %>% filter(sig_lvl == 95) %>% select(Start, Peak, End, Duration, Signal, Ongoing))

cat("\nPaper (Basele, Phillips & Shi 2025), as supplied by user:\n")
cat("  Explosive episode dated: January 2017 to November 2021\n")

cat("\n--- Subsample: December 2022 - January 2025 -----------------------\n")
print(sub_res$stats %>% select(n_obs, minw, gsadf, cv_90, cv_95, cv_99, reject_90, reject_95))
cat(sprintf("\nThis pipeline GSADF (Dec 2022 - Jan 2025 subsample): %.3f\n", sub_res$stats$gsadf))
cat("Paper GSADF (Dec 2022 - Jan 2025 subsample), as supplied by user: 2.9\n")

cat("\n=======================================================================\n")
cat("Series comparability caveat: this pipeline tests NDX PRICE-TO-SALES\n")
cat("(the only Nasdaq-100 series present in the workbook); the paper's\n")
cat("reported figures are for whatever price-based series it used. Any\n")
cat("gap between the two may reflect that construct difference rather\n")
cat("than a pipeline error - see README.md.\n")
