# Run the tests the way the required "cellDIVER tests" CI check does
# (.github/workflows/tests.yaml): no early failure limit, and the run fails
# on any failed expectation, error, skipped test or empty run.
#
#   Rscript ci_tests.R [--filter <regex>]
#
# Browser tests run the installed package, so reinstall first:
#   Rscript -e 'devtools::install(quick = TRUE, upgrade = "never")'

arguments <- commandArgs(trailingOnly = TRUE)
filter <- NULL
if (length(arguments) == 2L && arguments[[1]] == "--filter") {
  filter <- arguments[[2]]
} else if (length(arguments) > 0L) {
  stop("Usage: Rscript ci_tests.R [--filter <regex>]", call. = FALSE)
}

root <- suppressWarnings(
  system2("git", c("rev-parse", "--show-toplevel"), stdout = TRUE,
          stderr = FALSE)
)
if (length(root) != 1L || !is.null(attr(root, "status"))) root <- getwd()

Sys.setenv(NOT_CRAN = "true")
options(cli.dynamic = FALSE)
started <- Sys.time()
results <- as.data.frame(devtools::test(
  root,
  filter = filter,
  reporter = testthat::ProgressReporter$new(
    show_praise = FALSE, max_failures = .Machine$integer.max,
    update_interval = Inf
  ),
  stop_on_failure = FALSE
))

cat(
  "\n== CI-style summary ==\n",
  sprintf("Test files: %d (%.0f s)\n", length(unique(results$file)),
          as.numeric(Sys.time() - started, units = "secs")),
  sprintf("Test blocks: %d\n", nrow(results)),
  sprintf("Passed expectations: %d\n", sum(results$passed)),
  sprintf("Failed expectations: %d\n", sum(results$failed)),
  sprintf("Errors: %d\n", sum(results$error)),
  sprintf("Skipped tests: %d\n", sum(results$skipped)),
  sprintf("Warnings: %d\n", sum(results$warning)),
  sep = ""
)

# The same condition as the CI gate.
if (nrow(results) == 0L || sum(results$passed) == 0L ||
    any(results$failed > 0L | results$error | results$skipped)) {
  cat("FAIL: CI would fail (failures, errors, skips or an empty run).\n")
  quit(save = "no", status = 1L)
}
cat("PASS: CI's test gate would pass.\n")
