## 01_data_prep.R
##
## Reads the raw Bloomberg export (data/raw/AI_Layered_Price_to_Sales_20102026.xlsx)
## and turns it into one tidy, long, monthly panel:
##
##   layer | ticker | bloomberg_ticker | date | price_to_sales
##
## The workbook mixes two physical layouts:
##   - "Semis and Hardware" / "Hyperscalers": each ticker owns its own
##     (Date, Value, <blank>) column triplet, so five tickers side by side
##     do not share a date column.
##   - "Application" / "Nasdaq 100": one shared Date column followed by one
##     value column per ticker.
##
## Both layouts are read defensively: the code asserts that the literal
## header cell "Dates" is where it is expected to be, and fails loudly
## (rather than silently mis-parsing) if the sheet structure ever changes.

suppressPackageStartupMessages({
  library(readxl)
  library(dplyr)
  library(tidyr)
  library(purrr)
  library(lubridate)
})

RAW_XLSX <- file.path("data", "raw", "AI_Layered_Price_to_Sales_20102026.xlsx")
PANEL_CSV <- file.path("data", "processed", "monthly_panel.csv")

## ---------------------------------------------------------------------
## Helpers
## ---------------------------------------------------------------------

#' Turn a raw Bloomberg ticker ("NVDA US Equity", "2330 TT Equity",
#' "NDX Index") into a short display symbol ("NVDA", "2330TT", "NDX").
clean_ticker <- function(raw) {
  no_suffix <- sub(" (Equity|Index)$", "", raw)
  toks <- strsplit(no_suffix, " ")[[1]]
  if (length(toks) == 1) {
    return(toks[1])
  }
  if (grepl("^[0-9]+$", toks[1])) {
    return(paste0(toks[1], toks[2])) # e.g. "2330" "TT" -> "2330TT"
  }
  toks[1] # drop trailing exchange code, e.g. "ASML" "NA" -> "ASML"
}

#' Collapse a (date, value) series to one observation per calendar month,
#' keeping the last chronological observation within each month. This is
#' a no-op on data that is already monthly (our case), but makes the
#' pipeline correct if it is ever pointed at weekly/daily input.
resample_to_monthly <- function(dates, values) {
  ok <- order(dates)
  dates <- dates[ok]
  values <- values[ok]
  ym <- floor_date(dates, "month")
  keep <- !duplicated(ym, fromLast = TRUE) # last obs per month
  tibble(date = dates[keep], price_to_sales = values[keep])
}

#' Convert the Bloomberg missing-data marker to NA and coerce to numeric.
clean_value <- function(x) {
  x <- ifelse(x %in% c("#N/A N/A", "#N/A", "N/A", ""), NA, x)
  suppressWarnings(as.numeric(x))
}

#' Return an entire row of a data.frame/tibble as a plain character vector,
#' indexed by column position (row-then-column, unlike `df[[i]]` which is
#' column-then-row).
get_row <- function(df, row_idx) {
  unlist(df[row_idx, ], use.names = FALSE)
}

## ---------------------------------------------------------------------
## Sheet readers
## ---------------------------------------------------------------------

#' Layer 1 / Layer 2 style: repeating (date_col, value_col, blank) triplets.
#' ticker_row: row with "TICKER Equity" labels
#' header_row: row with literal "Dates" / "PX_TO_SALES_RATIO" labels
read_paired_sheet <- function(path, sheet, layer, ticker_row = 4, header_row = 5) {
  raw <- read_excel(path, sheet = sheet, col_names = FALSE, col_types = "text")

  date_cols <- seq(1, ncol(raw), by = 3)
  date_cols <- date_cols[!is.na(get_row(raw, ticker_row)[date_cols])]

  map_dfr(date_cols, function(dc) {
    vc <- dc + 1
    header_cell <- raw[[dc]][header_row]
    stopifnot(
      "Expected literal 'Dates' header not found - sheet layout changed" =
        identical(header_cell, "Dates")
    )

    raw_ticker <- raw[[dc]][ticker_row]
    dates_chr <- raw[[dc]][(header_row + 1):nrow(raw)]
    values_chr <- raw[[vc]][(header_row + 1):nrow(raw)]
    keep <- !is.na(dates_chr)

    dates <- as.Date(as.numeric(dates_chr[keep]), origin = "1899-12-30")
    values <- clean_value(values_chr[keep])

    first_valid <- which(!is.na(values))[1]
    if (is.na(first_valid)) {
      stop(sprintf("Series %s has no valid observations", raw_ticker))
    }
    dates <- dates[first_valid:length(dates)]
    values <- values[first_valid:length(values)]
    stopifnot(
      "Interior NA found after series start - investigate before proceeding" =
        !anyNA(values)
    )

    monthly <- resample_to_monthly(dates, values)
    monthly$layer <- layer
    monthly$ticker <- clean_ticker(raw_ticker)
    monthly$bloomberg_ticker <- raw_ticker
    monthly
  })
}

#' Layer 3 / Nasdaq 100 style: one shared date column, one value column
#' per ticker.
read_shared_date_sheet <- function(path, sheet, layer, ticker_row = 4, header_row = 6, date_col = 1) {
  raw <- read_excel(path, sheet = sheet, col_names = FALSE, col_types = "text")

  header_cell <- raw[[date_col]][header_row]
  stopifnot(
    "Expected literal 'Dates' header not found - sheet layout changed" =
      identical(header_cell, "Dates")
  )

  value_cols <- setdiff(seq_len(ncol(raw)), date_col)
  value_cols <- value_cols[!is.na(get_row(raw, ticker_row)[value_cols])]

  dates_chr <- raw[[date_col]][(header_row + 1):nrow(raw)]
  dates <- as.Date(as.numeric(dates_chr), origin = "1899-12-30")

  map_dfr(value_cols, function(vc) {
    raw_ticker <- raw[[vc]][ticker_row]
    values_chr <- raw[[vc]][(header_row + 1):nrow(raw)]
    values <- clean_value(values_chr)

    first_valid <- which(!is.na(values))[1]
    if (is.na(first_valid)) {
      stop(sprintf("Series %s has no valid observations", raw_ticker))
    }
    d <- dates[first_valid:length(dates)]
    v <- values[first_valid:length(values)]
    stopifnot(
      "Interior NA found after series start - investigate before proceeding" =
        !anyNA(v)
    )

    monthly <- resample_to_monthly(d, v)
    monthly$layer <- layer
    monthly$ticker <- clean_ticker(raw_ticker)
    monthly$bloomberg_ticker <- raw_ticker
    monthly
  })
}

## ---------------------------------------------------------------------
## Build the panel
## ---------------------------------------------------------------------

build_monthly_panel <- function(path = RAW_XLSX) {
  layer1 <- read_paired_sheet(path, "Semis and Hardware", "Layer 1 - Semis & Hardware")
  layer2 <- read_paired_sheet(path, "Hyperscalers", "Layer 2 - Hyperscalers")
  layer3 <- read_shared_date_sheet(path, "Application", "Layer 3 - Application")
  ndx <- read_shared_date_sheet(path, "Nasdaq 100", "Nasdaq 100 (validation)")

  panel <- bind_rows(layer1, layer2, layer3, ndx) %>%
    select(layer, ticker, bloomberg_ticker, date, price_to_sales) %>%
    arrange(layer, ticker, date)

  panel
}

## Always build and write the panel when this file is run or sourced
## (by Rscript directly, or from scripts/run_all.R).
dir.create(dirname(PANEL_CSV), showWarnings = FALSE, recursive = TRUE)
panel <- build_monthly_panel()
write.csv(panel, PANEL_CSV, row.names = FALSE)

cat("Wrote", nrow(panel), "rows to", PANEL_CSV, "\n")
print(
  panel %>%
    group_by(layer, ticker) %>%
    summarise(
      start = min(date), end = max(date), n_obs = n(),
      .groups = "drop"
    )
)
