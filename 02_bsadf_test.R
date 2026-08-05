## 02_bsadf_test.R
##
## PSY/BSADF bubble testing, one series at a time, using the `exuber`
## package exclusively for the econometrics (no hand-rolled BSADF math).
##
## Per-series pipeline:
##   1. minw  = exuber::psy_minw(T)   ->  r0 = (0.01 + 1.8/sqrt(T)) * T,
##      i.e. exactly the PSY(2015) minimum-window rule, computed on that
##      series' own sample length T (series start at different dates, so
##      T differs by series - this is why minw is computed inside the
##      function rather than once globally).
##   2. radf()        -> GSADF/SADF/ADF statistics + the BADF/BSADF sequences.
##   3. radf_wb_cv()   -> wild-bootstrap (Harvey, Leybourne, Sollis & Taylor,
##      2016) critical values at 90/95/99%, `nboot` replications.
##   4. datestamp()    -> BSADF date-stamped explosive episodes, filtered to
##      a minimum duration of floor(log(T)) months (PSY 2015 rule 1, using
##      floor() to match the original paper's definition; exuber's own
##      psy_ds() helper rounds instead, so we compute it ourselves).
##
## `datestamp()` is called with `nonrejected = TRUE` so the pipeline never
## errors out on a series that fails to reject the null - non-explosive
## series simply come back with zero episode rows.

suppressPackageStartupMessages({
  library(exuber)
  library(dplyr)
  library(tidyr)
  library(purrr)
  library(tibble)
})

options(exuber.show_progress = FALSE)
options(exuber.parallel = FALSE)

DEFAULT_NBOOT <- 2000L

#' Run the PSY/BSADF pipeline on a single series.
#'
#' @param dates Ascending Date vector (monthly, no gaps).
#' @param values Numeric vector, same length as `dates`, no NAs.
#' @param series_id Character label used in the output tables (e.g. "NVDA").
#' @param nboot Wild bootstrap replications (spec: 2000).
#' @param seed Integer RNG seed, for reproducibility of the wild bootstrap.
#'
#' @return list(stats = 1-row tibble, episodes = tibble with 0+ rows)
run_psy_bsadf <- function(dates, values, series_id, nboot = DEFAULT_NBOOT, seed = NULL) {
  stopifnot(
    "dates/values length mismatch" = length(dates) == length(values),
    "values contains NA - clean before calling run_psy_bsadf()" = !anyNA(values),
    "need at least 10 observations to compute a minimum window" = length(values) >= 10
  )

  df <- data.frame(date = dates, value = values)
  n_obs <- nrow(df)

  minw <- psy_minw(n_obs) # r0 = (0.01 + 1.8/sqrt(T)) * T, per series
  min_duration <- floor(log(n_obs)) # PSY(2015) rule 1: floor(log(T)) months

  rf <- radf(df, minw = minw)
  wb <- radf_wb_cv(df, minw = minw, nboot = nboot, seed = seed)

  gsadf_stat <- unname(rf$gsadf[["value"]])

  cv <- tidy(wb) %>%
    filter(id == "value") %>%
    select(sig, gsadf) %>%
    pivot_wider(names_from = sig, values_from = gsadf, names_prefix = "cv_")

  stats <- tibble(
    series = series_id,
    n_obs = n_obs,
    minw = minw,
    min_duration_months = min_duration,
    gsadf = gsadf_stat,
    cv_90 = cv$cv_90,
    cv_95 = cv$cv_95,
    cv_99 = cv$cv_99,
    reject_90 = gsadf_stat > cv$cv_90,
    reject_95 = gsadf_stat > cv$cv_95,
    reject_99 = gsadf_stat > cv$cv_99
  )

  episodes <- map_dfr(c(90, 95), function(lvl) {
    ds <- datestamp(rf, wb, min_duration = min_duration, sig_lvl = lvl, nonrejected = TRUE)
    if (length(ds) == 0) {
      return(tibble())
    }
    tidy(ds) %>% mutate(sig_lvl = lvl)
  })

  if (nrow(episodes) == 0) {
    episodes <- tibble(
      Start = as.Date(character()), Peak = as.Date(character()),
      End = as.Date(character()), Duration = integer(), Signal = character(),
      Ongoing = logical(), Nonrejected = logical(), sig_lvl = integer()
    )
  } else {
    episodes <- episodes %>% select(-id)
  }
  episodes <- episodes %>%
    mutate(series = series_id) %>%
    relocate(series)

  list(stats = stats, episodes = episodes)
}

#' Run run_psy_bsadf() over every (layer, ticker) group in a long panel.
#'
#' @param panel Data frame with columns layer, ticker, date, price_to_sales.
#' @param nboot Wild bootstrap replications, passed through.
#' @param seed_fn Function(series_id) -> integer seed, for reproducible but
#'   distinct RNG streams per series.
#'
#' @return list(stats = tibble, episodes = tibble)
run_psy_bsadf_panel <- function(panel, nboot = DEFAULT_NBOOT,
                                 seed_fn = function(id) 20250805L + sum(utf8ToInt(id))) {
  groups <- panel %>%
    distinct(layer, ticker) %>%
    arrange(layer, ticker)

  results <- pmap(groups, function(layer, ticker) {
    sub <- panel %>%
      filter(layer == .env$layer, ticker == .env$ticker) %>%
      arrange(date)

    cat(sprintf(
      "[%s] %s: T = %d (%s to %s)\n",
      layer, ticker, nrow(sub),
      format(min(sub$date)), format(max(sub$date))
    ))

    res <- run_psy_bsadf(
      dates = sub$date, values = sub$price_to_sales,
      series_id = ticker, nboot = nboot, seed = seed_fn(ticker)
    )
    res$stats$layer <- layer
    res$stats <- relocate(res$stats, layer)
    res$episodes$layer <- layer
    res$episodes <- relocate(res$episodes, layer)
    res
  })

  list(
    stats = map_dfr(results, "stats"),
    episodes = map_dfr(results, "episodes")
  )
}
