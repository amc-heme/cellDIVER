# Verify a change to cellDIVER: lint the lines you changed, then run the fast
# tests. Run it from anywhere inside the repository:
#
#   Rscript verify.R [--filter <regex> | --exclude <regex>] [--base <ref>]
#                    [--no-lint] [--no-tests] [--all-lines]
#
#   --filter <regex>   Run only the test files whose names match.
#   --exclude <regex>  Run every test file except those that match.
#                      Default: --exclude browser (no Chrome needed).
#   --base <ref>       Compare with this git ref. Default HEAD: uncommitted
#                      changes plus untracked files. origin/main covers
#                      everything on the branch.
#   --no-lint, --no-tests  Skip a step (a partial run).
#   --all-lines        Report lints anywhere in the changed files.
#
# Exit status 0 means clean: no lints on changed lines and no failed or
# erroring tests. Skipped tests are listed but do not fail verify (CI fails
# on them, and so does /celldiver-dev:check). A clean, complete run clears
# the list of unverified edits behind the end-of-turn note.

`%||%` <- function(x, y) if (is.null(x)) y else x

## 1. Arguments ####
parse_arguments <- function(arguments) {
  settings <- list(
    filter = NULL, exclude = "browser", base = "HEAD",
    lint = TRUE, tests = TRUE, all_lines = FALSE
  )
  position <- 1L
  while (position <= length(arguments)) {
    argument <- arguments[[position]]
    takes_value <- argument %in% c("--filter", "--exclude", "--base")
    if (takes_value && position == length(arguments)) {
      stop(argument, " needs a value", call. = FALSE)
    }
    value <- if (takes_value) arguments[[position + 1L]] else NULL
    if (argument == "--filter") {
      settings$filter <- value
      settings$exclude <- NULL
    } else if (argument == "--exclude") {
      settings$exclude <- value
      settings$filter <- NULL
    } else if (argument == "--base") {
      settings$base <- value
    } else if (argument == "--no-lint") {
      settings$lint <- FALSE
    } else if (argument == "--no-tests") {
      settings$tests <- FALSE
    } else if (argument == "--all-lines") {
      settings$all_lines <- TRUE
    } else {
      stop("Unknown argument: ", argument, call. = FALSE)
    }
    position <- position + if (takes_value) 2L else 1L
  }
  settings
}

## 2. Git: what changed ####
# Output lines of a git command run in `root`, or NULL when it fails.
run_git <- function(root, ...) {
  arguments <- vapply(
    c("-C", root, "-c", "core.quotePath=false", ...), shQuote, character(1)
  )
  output <- suppressWarnings(
    system2("git", arguments, stdout = TRUE, stderr = FALSE)
  )
  if (!is.null(attr(output, "status"))) return(NULL)
  output
}

repository_root <- function() {
  root <- run_git(getwd(), "rev-parse", "--show-toplevel")
  if (length(root) != 1L || !file.exists(file.path(root, "DESCRIPTION"))) {
    stop("Run verify from inside the cellDIVER repository.", call. = FALSE)
  }
  root
}

# HEAD itself, or the merge base with `base`, so that a branch is compared
# with where it started rather than with later commits on `base`.
comparison_point <- function(root, base) {
  if (identical(base, "HEAD")) return("HEAD")
  merge_base <- run_git(root, "merge-base", base, "HEAD")
  if (length(merge_base) != 1L) {
    stop(sprintf(
      "Cannot compare with '%s'. Check the name, or run git fetch first.",
      base
    ), call. = FALSE)
  }
  merge_base
}

# Changed R files with their changed line numbers, and whether their roxygen
# comments changed.
r_file_changes <- function(root, compare_to) {
  tracked <- run_git(
    root, "diff", "--name-only", "--diff-filter=d", compare_to, "--",
    "*.R", "*.r"
  ) %||% character()
  untracked <- run_git(
    root, "ls-files", "--others", "--exclude-standard", "--", "*.R", "*.r"
  ) %||% character()
  files <- unique(c(tracked, untracked))
  files <- files[file.exists(file.path(root, files))]
  changes <- lapply(files, function(file) {
    if (file %in% untracked) {
      content <- readLines(file.path(root, file), warn = FALSE)
      return(list(
        lines = seq_along(content),
        roxygen = startsWith(file, "R/") &&
          any(grepl("^[[:space:]]*#'", content))
      ))
    }
    diff <- run_git(
      root, "diff", "-U0", "--no-color", "--no-ext-diff", compare_to, "--",
      file
    ) %||% character()
    hunks <- regmatches(
      diff, regexec("^@@ -[0-9,]+ [+]([0-9]+)(,([0-9]+))? @@", diff)
    )
    lines <- unlist(lapply(hunks, function(match) {
      if (length(match) == 0L) return(integer())
      count <- if (nzchar(match[[4]])) as.integer(match[[4]]) else 1L
      seq.int(as.integer(match[[2]]), length.out = count)
    }))
    edited <- diff[grepl("^[+-]", diff) & !grepl("^(\\+\\+\\+|---) ", diff)]
    list(
      lines = sort(unique(lines)),
      # Only package code in R/ feeds devtools::document().
      roxygen = startsWith(file, "R/") &&
        any(grepl("^[+-][[:space:]]*#'", edited))
    )
  })
  names(changes) <- files
  changes
}

## 3. Lint ####
# .lintr rules on every changed file, plus object_usage_linter (undefined or
# unused objects) on package code once the package is loaded. It is not run
# on tests: testServer() supplies input, output and session implicitly.
lint_changes <- function(root, changes, package_loaded) {
  found <- lapply(names(changes), function(file) {
    path <- file.path(root, file)
    lints <- as.data.frame(lintr::lint(path))
    if (package_loaded && startsWith(file, "R/")) {
      usage <- as.data.frame(
        lintr::lint(path, linters = lintr::object_usage_linter())
      )
      if (nrow(usage) > 0L) lints <- rbind(lints, usage)
    }
    if (nrow(lints) == 0L) return(NULL)
    lints$file <- file
    lints$changed <- lints$line_number %in% changes[[file]]$lines
    lints
  })
  found <- Filter(Negate(is.null), found)
  if (length(found) == 0L) return(NULL)
  lints <- do.call(rbind, found)
  lints[order(lints$file, lints$line_number, lints$column_number), ]
}

## 4. Tests ####
# The reporter's output without spinner frames or backtraces (which can run
# to hundreds of lines per warning). The full output file keeps them.
compact_report <- function(report) {
  report <- sub("^.*\r", "", report)
  keep <- !grepl("^[\\x{2800}-\\x{28FF}]", report, perl = TRUE)
  in_backtrace <- FALSE
  separator <- paste0("^(", strrep("─", 5), "|-----)")
  for (index in seq_along(report)) {
    line <- report[[index]]
    if (identical(trimws(line), "Backtrace:")) {
      in_backtrace <- TRUE
    } else if (in_backtrace &&
               (!nzchar(trimws(line)) || grepl(separator, line))) {
      in_backtrace <- FALSE
    }
    if (in_backtrace) keep[[index]] <- FALSE
  }
  report <- report[keep]
  # Drop the blank line the reporter prints before each file's status line.
  status_line <- grepl("^[^ |]+ [|]", report)
  blank_before_status <- !nzchar(trimws(report)) &
    c(status_line[-1], FALSE)
  report[!blank_before_status]
}

run_tests <- function(root, settings, report_path) {
  Sys.setenv(NOT_CRAN = "true")
  # One final line per test file: no in-place updates, no spinner frames.
  options(cli.dynamic = FALSE)
  arguments <- list(
    path = root,
    reporter = testthat::ProgressReporter$new(
      show_praise = FALSE, max_failures = 100L, update_interval = Inf,
      file = report_path
    ),
    load_package = "none",
    stop_on_failure = FALSE
  )
  if (!is.null(settings$filter)) arguments$filter <- settings$filter
  if (!is.null(settings$exclude)) {
    arguments$filter <- settings$exclude
    arguments$invert <- TRUE
  }
  # Package code prints progress lines and messages while tests run; keep
  # them out of the summary (they are saved with the full output).
  messages <- utils::capture.output(
    printed <- utils::capture.output(
      results <- do.call(testthat::test_local, arguments),
      type = "output"
    ),
    type = "message"
  )
  results <- as.data.frame(results)
  list(
    console = c(printed, messages),
    files = length(unique(results$file)),
    passed = sum(results$passed),
    failed = sum(results$failed),
    errors = sum(results$error),
    skipped = sum(results$skipped),
    warnings = sum(results$warning)
  )
}

## 5. Unverified-edits list ####
unverified_list_path <- function(root) {
  git_dir <- run_git(root, "rev-parse", "--absolute-git-dir")
  if (length(git_dir) != 1L) return(NA_character_)
  file.path(git_dir, "celldiver-dev", "unverified")
}

## 6. Main ####
heading <- function(text) cat("\n== ", text, " ==\n", sep = "")

main <- function(arguments) {
  settings <- parse_arguments(arguments)
  root <- repository_root()
  compare_to <- comparison_point(root, settings$base)
  changes <- r_file_changes(root, compare_to)
  state_directory <- dirname(unverified_list_path(root))
  output_path <- file.path(state_directory, "verify-output.txt")
  problems <- character()
  incomplete <- character()

  heading(sprintf(
    "verify: %d changed R file(s) compared with %s",
    length(changes), settings$base
  ))
  if (length(changes) > 0L) cat(paste0("  ", names(changes)), sep = "\n")

  # Load once: object_usage_linter and the tests both need the package.
  started <- Sys.time()
  loaded <- tryCatch(
    {
      suppressPackageStartupMessages(
        pkgload::load_all(root, helpers = FALSE, quiet = TRUE)
      )
      TRUE
    },
    error = function(error) {
      cat("\ndevtools::load_all() failed:\n", conditionMessage(error), "\n",
          "Run /celldiver-dev:doctor to check the R library.\n", sep = "")
      FALSE
    }
  )
  if (!loaded) {
    problems <- c(problems, "the package does not load")
  } else {
    cat(sprintf("\nPackage loaded in %.1f s.\n",
                as.numeric(Sys.time() - started, units = "secs")))
  }

  if (settings$lint) {
    heading("lint (.lintr rules, plus object_usage_linter on R/)")
    if (!requireNamespace("lintr", quietly = TRUE)) {
      cat('lintr is not installed: install.packages("lintr")\n')
      incomplete <- c(incomplete, "lint skipped (lintr not installed)")
    } else if (length(changes) == 0L) {
      cat("No changed R files.\n")
    } else {
      lints <- lint_changes(root, changes, loaded)
      shown <- if (is.null(lints)) {
        NULL
      } else if (settings$all_lines) {
        lints
      } else {
        lints[lints$changed, , drop = FALSE]
      }
      if (is.null(shown) || nrow(shown) == 0L) {
        cat("No lints on changed lines.\n")
      } else {
        cat(sprintf(
          "%s:%d:%d: %s [%s]\n", shown$file, shown$line_number,
          shown$column_number, shown$message, shown$linter
        ), sep = "")
        problems <- c(problems, sprintf("%d lint(s)", nrow(shown)))
      }
      hidden <- if (is.null(lints)) 0L else sum(!lints$changed)
      if (hidden > 0L && !settings$all_lines) {
        cat(sprintf(
          "(%d older lint(s) on unchanged lines not shown; --all-lines)\n",
          hidden
        ))
      }
    }
    roxygen_files <- names(changes)[vapply(
      changes, function(change) change$roxygen, logical(1)
    )]
    if (length(roxygen_files) > 0L) {
      cat(
        "\nRoxygen comments changed in: ",
        paste(roxygen_files, collapse = ", "), "\n",
        "Run devtools::document() and keep the NAMESPACE and man/ changes.\n",
        sep = ""
      )
    }
  } else {
    incomplete <- c(incomplete, "lint skipped (--no-lint)")
  }

  if (settings$tests && loaded) {
    description <- if (!is.null(settings$filter)) {
      sprintf("files matching '%s'", settings$filter)
    } else {
      sprintf("all files except those matching '%s'", settings$exclude)
    }
    heading(sprintf("tests: %s", description))
    dir.create(state_directory, showWarnings = FALSE, recursive = TRUE)
    report_path <- tempfile("verify-report-", fileext = ".txt")
    started <- Sys.time()
    results <- run_tests(root, settings, report_path)
    report <- readLines(report_path, warn = FALSE)
    cat(compact_report(report), sep = "\n")
    writeLines(
      c(report, "", "== console output and messages ==", results$console),
      output_path
    )
    cat(sprintf(
      paste0(
        "\n%d file(s) in %.1f s: %d passed, %d failed, %d errors, ",
        "%d skipped, %d warnings\n"
      ),
      results$files, as.numeric(Sys.time() - started, units = "secs"),
      results$passed, results$failed, results$errors, results$skipped,
      results$warnings
    ))
    cat(sprintf(
      "Full output (backtraces, console prints, messages): %s\n", output_path
    ))
    if (results$files == 0L) {
      problems <- c(problems, "no test files matched")
    }
    if (results$failed + results$errors > 0L) {
      problems <- c(problems, sprintf(
        "%d failed expectation(s) and %d error(s)",
        results$failed, results$errors
      ))
    }
    if (results$skipped > 0L) {
      cat("Skipped tests do not fail verify, but CI fails on them.\n")
    }
  } else if (!settings$tests) {
    incomplete <- c(incomplete, "tests skipped (--no-tests)")
  }

  heading("result")
  if (length(problems) > 0L) {
    cat("NOT CLEAN: ", paste(problems, collapse = "; "), ".\n", sep = "")
    cat(
      "Fix the lines you changed. For a deliberate exception, add",
      "`# nolint: <linter_name>.` with a reason",
      "(.github/copilot-instructions.md, 2.7).\n"
    )
    return(1L)
  }
  if (length(incomplete) > 0L) {
    cat("PARTIAL: ", paste(incomplete, collapse = "; "),
        ". Nothing else to fix.\n", sep = "")
    return(if (any(grepl("not installed", incomplete))) 1L else 0L)
  }
  list_path <- unverified_list_path(root)
  if (!is.na(list_path) && file.exists(list_path)) unlink(list_path)
  cat("CLEAN: no lints on changed lines, and the tests pass.\n")
  0L
}

quit(save = "no", status = main(commandArgs(trailingOnly = TRUE)))
