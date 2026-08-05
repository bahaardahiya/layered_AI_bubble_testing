## run_pipeline.R
##
## Main entry point for Layers 1-3 (run AFTER scripts/run_validation.R).
##
## For every ticker in every layer:
##   - GSADF statistic (R/02_bsadf_test.R, backed by exuber::radf)
##   - 90/95/99% wild-bootstrap critical values (exuber::radf_wb_cv, 2000 reps)
##   - reject/accept the null of no explosive behaviour at each level
##   - BSADF date-stamped explosive episodes (exuber::datestamp), filtered
##     to a minimum duration of floor(log(T)) months
##
## Outputs:
##   output/tables/psy_bsadf_results.csv   - one tidy CSV, all test
##                                            statistics and episode dates
##   output/figures/layer1_semis_hardware.png
##   output/figures/layer2_hyperscalers.png
##   output/figures/layer3_application.png
##
## No interpretation is performed here - this script only runs the tests
## and writes out what they return.

suppressPackageStartupMessages({
  library(dplyr)
})

source("R/01_data_prep.R")
source("R/02_bsadf_test.R")
source("R/03_plotting.R")

NBOOT <- 2000L

panel <- read.csv("data/processed/monthly_panel.csv", stringsAsFactors = FALSE)
panel$date <- as.Date(panel$date)

layers <- panel %>%
  filter(layer != "Nasdaq 100 (validation)")

cat("Running PSY/BSADF (exuber, nboot =", NBOOT, ") on", n_distinct(layers$ticker), "series...\n\n")
res <- run_psy_bsadf_panel(layers, nboot = NBOOT)

## ---------------------------------------------------------------------
## One tidy CSV: test statistics joined to episode dates. Series with no
## episode at either significance level still appear (one row, episode
## columns NA); series with multiple episodes get one row per episode
## per significance level.
## ---------------------------------------------------------------------
episodes_prefixed <- res$episodes %>%
  rename(
    episode_sig_lvl = sig_lvl,
    episode_start = Start,
    episode_peak = Peak,
    episode_end = End,
    episode_duration_months = Duration,
    episode_signal = Signal,
    episode_ongoing = Ongoing,
    episode_gsadf_nonrejected_at_95pct = Nonrejected
  )

combined <- res$stats %>%
  left_join(episodes_prefixed, by = c("layer", "series"))

dir.create("output/tables", showWarnings = FALSE, recursive = TRUE)
write.csv(combined, "output/tables/psy_bsadf_results.csv", row.names = FALSE)
cat("\nWrote output/tables/psy_bsadf_results.csv (", nrow(combined), "rows )\n")

## ---------------------------------------------------------------------
## Faceted plots, one per layer, series with shaded explosive episodes
## ---------------------------------------------------------------------
layer_plot_specs <- list(
  list(layer = "Layer 1 - Semis & Hardware", file = "layer1_semis_hardware"),
  list(layer = "Layer 2 - Hyperscalers", file = "layer2_hyperscalers"),
  list(layer = "Layer 3 - Application", file = "layer3_application")
)

for (spec in layer_plot_specs) {
  gg <- plot_layer(layers, res$episodes, spec$layer, sig_lvl = 95)
  save_figure(gg, spec$file)
}

cat("\nDone.\n")
