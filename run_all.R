## run_all.R
##
## Single entry point. Run from the project root:
##   Rscript scripts/run_all.R
##
## Order matters: data prep must run first, validation is run before the
## layer pipeline per the project spec (it is a gate the user reviews
## manually - this script does not halt on divergence, it just runs both
## stages and writes their output; see output/validation/ and README.md
## for the validation numbers and the caveat about what they mean).

cat("== 1/3 Data prep ==\n")
source("R/01_data_prep.R")

cat("\n== 2/3 Validation (Nasdaq-100) ==\n")
source("scripts/run_validation.R")

cat("\n== 3/3 Layer pipeline ==\n")
source("scripts/run_pipeline.R")

cat("\nAll done. See output/tables/, output/figures/, output/validation/.\n")
