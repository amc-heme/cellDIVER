# Checks that this machine can develop and test cellDIVER: R packages against
# the versions DESCRIPTION requires, the tools the celldiver-dev skills use,
# and Chrome for browser tests. Base R only: no packages are loaded, so it is
# fast and still works when the R library is broken.
#
#   Rscript environment_check.R [--project <dir>] [--quiet | --hook]
#                               [--skip <checks>]
#
#   (no flag)  Full report: problems first, then what is fine.
#   --quiet    Only problems; prints nothing when everything is fine.
#   --hook     SessionStart hook mode: prints JSON only when there are
#              problems (a one-line note for the user, details for Claude).
#   --skip     Comma-separated checks to leave out: imports, suggests,
#              tools, chrome, optional.
#
# The project defaults to CLAUDE_PROJECT_DIR, else the working directory.
# Versions come from the library this R session uses (.libPaths()), which
# follows R_LIBS and R_LIBS_USER, including settings in .Renviron.

`%||%` <- function(x, y) if (is.null(x) || length(x) == 0L) y else x

## 1. Arguments ####
parse_arguments <- function(arguments) {
  settings <- list(project = NULL, mode = "full", skip = character())
  position <- 1L
  while (position <= length(arguments)) {
    argument <- arguments[[position]]
    if (argument == "--quiet") {
      settings$mode <- "quiet"
    } else if (argument == "--hook") {
      settings$mode <- "hook"
    } else if (argument %in% c("--project", "--skip") &&
               position < length(arguments)) {
      value <- arguments[[position + 1L]]
      if (argument == "--project") {
        settings$project <- value
      } else {
        settings$skip <- trimws(strsplit(value, ",", fixed = TRUE)[[1]])
      }
      position <- position + 1L
    } else {
      stop("Unknown argument: ", argument, call. = FALSE)
    }
    position <- position + 1L
  }
  settings
}

## 2. Requirements from DESCRIPTION ####
read_description <- function(project) {
  path <- file.path(project, "DESCRIPTION")
  if (!file.exists(path)) return(NULL)
  fields <- c(
    "Package", "Depends", "Imports", "Suggests", "Remotes",
    "Config/roxygen2/version", "RoxygenNote"
  )
  as.list(read.dcf(path, fields = fields)[1, ])
}

# "pkg (>= 1.2)" entries -> data frame of package and minimum version.
parse_dependencies <- function(field) {
  dependencies <- data.frame(
    package = character(), minimum = character(), stringsAsFactors = FALSE
  )
  if (is.null(field) || is.na(field) || !nzchar(trimws(field))) {
    return(dependencies)
  }
  entries <- trimws(strsplit(field, ",", fixed = TRUE)[[1]])
  entries <- entries[nzchar(entries)]
  minimum <- rep(NA_character_, length(entries))
  has_minimum <- grepl(">=", entries, fixed = TRUE)
  minimum[has_minimum] <- trimws(sub(
    "^[^(]*[(][[:space:]]*>=[[:space:]]*([^)[:space:]]+).*$", "\\1",
    entries[has_minimum]
  ))
  data.frame(
    package = trimws(sub("[(].*$", "", entries)),
    minimum = minimum,
    stringsAsFactors = FALSE
  )
}

# "github::amc-heme/SCUBA" -> c(SCUBA = "amc-heme/SCUBA")
parse_remotes <- function(field) {
  if (is.null(field) || is.na(field)) return(character())
  entries <- trimws(strsplit(field, ",", fixed = TRUE)[[1]])
  entries <- entries[nzchar(entries)]
  repositories <- sub("[@#].*$", "", sub("^[A-Za-z]+::", "", entries))
  names(repositories) <- basename(repositories)
  repositories
}

## 3. Installed versions and install hints ####
installed_version <- function(package) {
  path <- find.package(package, quiet = TRUE)
  if (length(path) == 0L) return(NA_character_)
  version <- tryCatch(
    read.dcf(file.path(path[[1]], "DESCRIPTION"), fields = "Version")[1, 1],
    error = function(error) NA_character_
  )
  unname(version)
}

is_older <- function(installed, minimum) {
  if (is.na(installed) || is.na(minimum)) return(FALSE)
  isTRUE(tryCatch(
    package_version(installed) < package_version(minimum),
    error = function(error) FALSE
  ))
}

base_packages <- c(
  "base", "compiler", "datasets", "graphics", "grDevices", "grid",
  "methods", "parallel", "splines", "stats", "stats4", "tcltk", "tools",
  "utils"
)
bioconductor_packages <- c(
  "BiocGenerics", "BiocParallel", "DelayedArray", "edgeR", "HDF5Array",
  "limma", "MatrixGenerics", "rhdf5", "S4Vectors", "SingleCellExperiment",
  "SummarizedExperiment"
)

install_hint <- function(package, remotes) {
  if (package %in% base_packages) {
    "ships with R: update R"
  } else if (package %in% names(remotes)) {
    sprintf('remotes::install_github("%s")', remotes[[package]])
  } else if (package %in% bioconductor_packages) {
    sprintf('BiocManager::install("%s")', package)
  } else {
    sprintf('install.packages("%s")', package)
  }
}

## 4. Checks ####
# Each finding: status ("problem", "ok" or "info"), label, detail, fix.
finding <- function(status, label, detail = "", fix = NA_character_) {
  list(status = status, label = label, detail = detail, fix = fix)
}

# `purpose` describes every package; `purposes` (named) overrides it for some.
check_packages <- function(dependencies, remotes, required, purpose = "",
                           purposes = character()) {
  findings <- list()
  for (row in seq_len(nrow(dependencies))) {
    package <- dependencies$package[[row]]
    minimum <- dependencies$minimum[[row]]
    if (identical(package, "R")) next
    installed <- installed_version(package)
    needs <- if (is.na(minimum)) "" else sprintf(" (needs >= %s)", minimum)
    detail <- if (package %in% names(purposes)) purposes[[package]] else purpose
    findings[[length(findings) + 1L]] <- if (is.na(installed)) {
      finding(
        if (package %in% required) "problem" else "info",
        sprintf("%s not installed%s", package, needs),
        detail, install_hint(package, remotes)
      )
    } else if (is_older(installed, minimum)) {
      finding(
        "problem", sprintf("%s %s%s", package, installed, needs),
        detail, install_hint(package, remotes)
      )
    } else {
      finding("ok", sprintf("%s %s", package, installed))
    }
  }
  findings
}

check_r_version <- function(description) {
  depends <- parse_dependencies(description$Depends)
  minimum <- depends$minimum[depends$package == "R"]
  current <- as.character(getRversion())
  if (length(minimum) == 1L && is_older(current, minimum)) {
    return(list(finding(
      "problem", sprintf("R %s (needs >= %s)", current, minimum),
      fix = "install a newer R"
    )))
  }
  list(finding("ok", sprintf("R %s", current)))
}

check_tools <- function(description) {
  roxygen_version <- description[["Config/roxygen2/version"]]
  if (is.null(roxygen_version) || is.na(roxygen_version)) {
    roxygen_version <- description$RoxygenNote %||% NA_character_
  }
  tools <- data.frame(
    package = c("devtools", "lintr", "roxygen2"),
    minimum = c(NA_character_, NA_character_, roxygen_version),
    stringsAsFactors = FALSE
  )
  findings <- check_packages(
    tools, character(), required = tools$package,
    purpose = "used by devtools::load_all(), test(), document() and verify"
  )
  lapply(findings, function(item) {
    if (startsWith(item$label, "roxygen2 ") && item$status == "problem" &&
        !grepl("not installed", item$label, fixed = TRUE)) {
      item$detail <- paste(
        "older than the roxygen2 that generated man/;",
        "document() would rewrite every page"
      )
    }
    item
  })
}

find_chrome <- function() {
  configured <- Sys.getenv("CHROMOTE_CHROME")
  if (nzchar(configured)) {
    return(if (file.exists(configured)) configured else NA_character_)
  }
  candidates <- c(
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    path.expand(
      "~/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
    ),
    "/Applications/Chromium.app/Contents/MacOS/Chromium",
    "C:/Program Files/Google/Chrome/Application/chrome.exe",
    "C:/Program Files (x86)/Google/Chrome/Application/chrome.exe"
  )
  found <- candidates[file.exists(candidates)]
  if (length(found) > 0L) return(found[[1]])
  on_path <- Sys.which(c(
    "google-chrome", "google-chrome-stable", "chromium-browser", "chromium",
    "chrome"
  ))
  on_path <- on_path[nzchar(on_path)]
  if (length(on_path) > 0L) return(unname(on_path[[1]]))
  # chromote can also download its own headless Chrome into this cache.
  cache <- file.path(tools::R_user_dir("chromote", which = "cache"))
  if (dir.exists(cache) && length(list.files(cache)) > 0L) {
    return(paste("chromote-managed Chrome in", cache))
  }
  NA_character_
}

check_chrome <- function() {
  chrome <- find_chrome()
  if (is.na(chrome)) {
    configured <- Sys.getenv("CHROMOTE_CHROME")
    return(list(finding(
      "problem",
      if (nzchar(configured)) {
        sprintf("CHROMOTE_CHROME points to a missing file: %s", configured)
      } else {
        "Chrome not found"
      },
      "browser tests (shinytest2) need Chrome or Chromium",
      paste(
        "install Google Chrome, or set CHROMOTE_CHROME to the browser's",
        "executable"
      )
    )))
  }
  list(finding("ok", sprintf("Chrome: %s", chrome)))
}

check_optional <- function() {
  julia <- Sys.which("julia")
  if (!nzchar(julia) && file.exists(path.expand("~/.juliaup/bin/julia"))) {
    julia <- path.expand("~/.juliaup/bin/julia")
  }
  list(finding(
    "info",
    sprintf("Julia: %s", if (nzchar(julia)) unname(julia) else "not found"),
    paste(
      "needed only for file-backed .h5ad/.h5mu through SCUBA's Julia",
      "engine; its tests run with CELLDIVER_TEST_JULIA=true"
    )
  ))
}

run_checks <- function(description, skip) {
  remotes <- parse_remotes(description$Remotes)
  findings <- check_r_version(description)
  if (!"imports" %in% skip) {
    findings <- c(findings, check_packages(
      parse_dependencies(description$Imports), remotes,
      required = parse_dependencies(description$Imports)$package,
      purpose = "needed to load cellDIVER"
    ))
  }
  if (!"suggests" %in% skip) {
    findings <- c(findings, check_packages(
      parse_dependencies(description$Suggests), remotes,
      required = c("testthat", "shinytest2", "withr"),
      purpose = "optional (Suggests)",
      purposes = c(
        testthat = "needed for tests",
        shinytest2 = "needed for browser tests",
        withr = "needed for tests",
        reticulate = "needed only for AnnData/MuData objects through Python",
        anndata = "needed only for AnnData objects through Python"
      )
    ))
  }
  if (!"tools" %in% skip) findings <- c(findings, check_tools(description))
  if (!"chrome" %in% skip) findings <- c(findings, check_chrome())
  if (!"optional" %in% skip) findings <- c(findings, check_optional())
  findings
}

## 5. Output ####
json_string <- function(text) {
  text <- gsub("\\", "\\\\", text, fixed = TRUE)
  text <- gsub("\"", "\\\"", text, fixed = TRUE)
  text <- gsub("\n", "\\n", text, fixed = TRUE)
  text <- gsub("\r", "\\r", text, fixed = TRUE)
  text <- gsub("\t", "\\t", text, fixed = TRUE)
  paste0("\"", text, "\"")
}

install_all_hint <- paste(
  "To install or update everything, run in R from the repo root:",
  "  remotes::install_deps(dependencies = TRUE,",
  "                        repos = BiocManager::repositories())",
  sep = "\n"
)

problem_lines <- function(problems) {
  vapply(problems, function(item) {
    line <- paste0("- ", item$label)
    if (nzchar(item$detail)) line <- paste0(line, ": ", item$detail)
    if (!is.na(item$fix)) line <- paste0(line, "\n    fix: ", item$fix)
    line
  }, character(1))
}

hook_output <- function(problems) {
  labels <- vapply(problems, function(item) item$label, character(1))
  shown <- paste(utils::head(labels, 4L), collapse = "; ")
  if (length(labels) > 4L) {
    shown <- sprintf("%s; and %d more", shown, length(labels) - 4L)
  }
  note <- sprintf(
    "celldiver-dev setup: %s. Run /celldiver-dev:doctor for fixes.", shown
  )
  context <- paste(
    c(
      sprintf(
        paste(
          "celldiver-dev environment check at session start (R %s; library:",
          "%s) found problems. devtools::load_all(), tests and",
          "/celldiver-dev:verify can fail until they are fixed; if an R",
          "command cannot load cellDIVER, this is the likely cause. If",
          "cellDIVER's dependencies are installed in another library, run R",
          "commands with R_LIBS set to it."
        ),
        getRversion(), paste(.libPaths(), collapse = ", ")
      ),
      problem_lines(problems)
    ),
    collapse = "\n"
  )
  cat(sprintf(
    paste0(
      "{\"systemMessage\": %s, \"hookSpecificOutput\": ",
      "{\"hookEventName\": \"SessionStart\", \"additionalContext\": %s}}\n"
    ),
    json_string(note), json_string(context)
  ))
}

text_output <- function(findings, problems, settings, project) {
  if (settings$mode == "quiet" && length(problems) == 0L) return(invisible())
  cat(
    "cellDIVER environment check\n",
    sprintf("R %s; library: %s\n", getRversion(),
            paste(.libPaths(), collapse = ", ")),
    sprintf("Project: %s\n\n", project),
    sep = ""
  )
  if (length(problems) > 0L) {
    cat(sprintf("Problems (%d):\n", length(problems)))
    cat(problem_lines(problems), sep = "\n")
    cat("\n", install_all_hint, "\n", sep = "")
  } else {
    cat("No problems found.\n")
  }
  if (settings$mode == "quiet") return(invisible())
  statuses <- vapply(findings, function(item) item$status, character(1))
  ok <- vapply(findings[statuses == "ok"], function(item) item$label,
               character(1))
  if (length(ok) > 0L) {
    cat(sprintf("\nOK (%d):\n", length(ok)))
    cat(strwrap(paste(ok, collapse = ", "), width = 78, indent = 2,
                exdent = 2), sep = "\n")
  }
  information <- findings[statuses == "info"]
  if (length(information) > 0L) {
    cat("\nOptional:\n")
    cat(vapply(information, function(item) {
      line <- paste0("- ", item$label)
      if (nzchar(item$detail)) line <- paste0(line, " (", item$detail, ")")
      line
    }, character(1)), sep = "\n")
  }
  invisible()
}

main <- function(arguments) {
  settings <- parse_arguments(arguments)
  project <- settings$project %||% Sys.getenv("CLAUDE_PROJECT_DIR")
  if (!nzchar(project)) project <- getwd()
  description <- read_description(project)
  if (is.null(description)) {
    if (settings$mode != "hook") {
      cat(sprintf(
        "No DESCRIPTION in %s. Run this from the cellDIVER repo root.\n",
        project
      ))
    }
    return(0L)
  }
  findings <- run_checks(description, settings$skip)
  statuses <- vapply(findings, function(item) item$status, character(1))
  problems <- findings[statuses == "problem"]
  if (settings$mode == "hook") {
    if (length(problems) > 0L) hook_output(problems)
  } else {
    text_output(findings, problems, settings, project)
  }
  0L
}

arguments <- commandArgs(trailingOnly = TRUE)
status <- if ("--hook" %in% arguments) {
  # A broken check must never disturb session start.
  tryCatch(main(arguments), error = function(error) 0L)
} else {
  main(arguments)
}
quit(save = "no", status = status)
