## 03_plotting.R
##
## PSY-paper-style plots: the raw series (price-to-sales ratio) plotted
## over time, with shaded rectangles marking the BSADF date-stamped
## explosive episodes (from datestamp(), via 02_bsadf_test.R). Facets by
## ticker within a layer.
##
## This deliberately does NOT use exuber::autoplot(), which plots the
## BSADF test-statistic sequence against its critical value - useful as a
## diagnostic, but not "the series with shaded explosive periods" the
## deliverable asks for. The shading rectangles below are still built
## entirely from exuber's datestamp() output (Start/End), so no bubble
## dating logic is reimplemented here.

suppressPackageStartupMessages({
  library(ggplot2)
  library(dplyr)
})

SHADE_FILL <- "#2166AC"
SHADE_ALPHA <- 0.22

#' Faceted plot of every ticker in one layer, with explosive episodes shaded.
#'
#' @param panel Long panel (layer, ticker, date, price_to_sales).
#' @param episodes Episode table from run_psy_bsadf_panel() (must include
#'   layer, series, Start, End, sig_lvl).
#' @param layer_name Value of `layer` to plot.
#' @param sig_lvl Which datestamp significance level to shade (90 or 95).
#' @param ncol Optional facet column count.
plot_layer <- function(panel, episodes, layer_name, sig_lvl = 95, ncol = NULL) {
  df <- panel %>% filter(layer == .env$layer_name)
  eps <- episodes %>%
    filter(layer == .env$layer_name, sig_lvl == .env$sig_lvl) %>%
    rename(ticker = series)

  gg <- ggplot(df, aes(x = date, y = price_to_sales))

  if (nrow(eps) > 0) {
    gg <- gg + geom_rect(
      data = eps,
      aes(xmin = Start, xmax = End, ymin = -Inf, ymax = Inf),
      inherit.aes = FALSE, fill = SHADE_FILL, alpha = SHADE_ALPHA
    )
  }

  gg +
    geom_line(colour = "black", linewidth = 0.45) +
    facet_wrap(~ticker, scales = "free_y", ncol = ncol) +
    labs(
      title = layer_name,
      subtitle = sprintf(
        "Price-to-sales ratio; shaded = BSADF explosive episode (%d%% wild-bootstrap critical value, min. duration = floor(log T) months)",
        sig_lvl
      ),
      x = NULL, y = "Price / Sales"
    ) +
    theme_minimal(base_size = 11) +
    theme(
      strip.text = element_text(face = "bold"),
      panel.grid.minor = element_blank(),
      plot.subtitle = element_text(size = 8, colour = "grey30")
    )
}

#' Single-series plot (used for the Nasdaq-100 validation series).
plot_single_series <- function(dates, values, episodes, title, y_lab = "Price / Sales", sig_lvl = 95) {
  df <- data.frame(date = dates, value = values)
  eps <- episodes %>% filter(sig_lvl == .env$sig_lvl)

  gg <- ggplot(df, aes(x = date, y = value))
  if (nrow(eps) > 0) {
    gg <- gg + geom_rect(
      data = eps,
      aes(xmin = Start, xmax = End, ymin = -Inf, ymax = Inf),
      inherit.aes = FALSE, fill = SHADE_FILL, alpha = SHADE_ALPHA
    )
  }
  gg +
    geom_line(colour = "black", linewidth = 0.5) +
    labs(
      title = title,
      subtitle = sprintf(
        "Shaded = BSADF explosive episode (%d%% wild-bootstrap critical value, min. duration = floor(log T) months)",
        sig_lvl
      ),
      x = NULL, y = y_lab
    ) +
    theme_minimal(base_size = 12) +
    theme(panel.grid.minor = element_blank())
}

#' Save a ggplot to output/figures/<name>.png with sensible defaults.
save_figure <- function(gg, name, width = 11, height = 7, dpi = 150) {
  dir.create("output/figures", showWarnings = FALSE, recursive = TRUE)
  path <- file.path("output", "figures", paste0(name, ".png"))
  ggsave(path, gg, width = width, height = height, dpi = dpi)
  cat("Saved", path, "\n")
  invisible(path)
}
