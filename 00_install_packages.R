## 00_install_packages.R
##
## Run this once before anything else. Installs every package the
## pipeline depends on. `exuber` provides the PSY/BSADF/GSADF econometrics
## (radf, radf_wb_cv, datestamp, psy_minw) - nothing in this repo
## reimplements that math.

pkgs <- c(
  "exuber", # PSY/BSADF/GSADF testing (CRAN)
  "readxl", # reads the .xlsx source workbook
  "dplyr", "tidyr", "purrr", "tibble", # tidy data wrangling
  "lubridate", # date handling
  "ggplot2" # plotting
)

missing <- pkgs[!vapply(pkgs, requireNamespace, logical(1), quietly = TRUE)]
if (length(missing) > 0) {
  install.packages(missing, repos = "https://cloud.r-project.org")
}

invisible(lapply(pkgs, library, character.only = TRUE))
cat("All packages installed and loadable:", paste(pkgs, collapse = ", "), "\n")
