# PostToolUse hook (Edit|MultiEdit|Write): syntax-check an edited R file, and
# list it as unverified until /celldiver-dev:verify passes.
#
# Only parse() runs here, so this stays fast and never reports style. A
# syntax error goes to Claude right away (exit 2 shows stderr to Claude; the
# edit itself has already happened). Lint and tests run in
# /celldiver-dev:verify, which Claude runs after finishing a change.

script_file <- sub(
  "^--file=", "",
  grep("^--file=", commandArgs(trailingOnly = FALSE), value = TRUE)[1]
)
source(file.path(dirname(script_file), "hook_utils.R"))

list_as_unverified <- function(relative, input) {
  list_path <- unverified_list_path(project_directory(input))
  if (is.na(list_path)) return(invisible(FALSE))
  dir.create(dirname(list_path), showWarnings = FALSE, recursive = TRUE)
  listed <- if (file.exists(list_path)) {
    readLines(list_path, warn = FALSE)
  } else {
    character()
  }
  if (!relative %in% listed) {
    cat(relative, file = list_path, sep = "\n", append = TRUE)
  }
  invisible(TRUE)
}

main <- function() {
  if (!requireNamespace("jsonlite", quietly = TRUE)) return(0L)
  input <- read_hook_input()
  file_path <- input$tool_input$file_path
  if (is.null(input) || !is_single_string(file_path) ||
      !grepl("[.][Rr]$", file_path)) {
    return(0L)
  }

  absolute <- absolute_path(file_path, input)
  if (!file.exists(absolute)) return(0L)
  relative <- project_relative_path(absolute, input)
  if (!is.na(relative)) list_as_unverified(relative, input)

  parsed <- tryCatch(
    parse(absolute, keep.source = FALSE, encoding = "UTF-8"),
    error = function(error) error
  )
  if (inherits(parsed, "error")) {
    message(sprintf(
      "R syntax error in %s. Fix it before continuing:\n%s",
      if (is.na(relative)) absolute else relative,
      conditionMessage(parsed)
    ))
    return(2L)
  }
  0L
}

quit(save = "no", status = main())
