# Helpers shared by the celldiver-dev R hooks (sourced, not run directly).
# Base R plus jsonlite; R >= 3.5, so no base `%||%`.

`%||%` <- function(x, y) if (is.null(x)) y else x

is_single_string <- function(x) {
  is.character(x) && length(x) == 1L && !is.na(x) && nzchar(x)
}

# The hook's JSON input from stdin, or NULL when it is empty or not valid
# JSON, so a hook can allow the action instead of failing.
read_hook_input <- function() {
  text <- paste(readLines(file("stdin"), warn = FALSE), collapse = "\n")
  if (!nzchar(trimws(text))) return(NULL)
  tryCatch(
    jsonlite::fromJSON(text, simplifyVector = FALSE),
    error = function(error) NULL
  )
}

# normalizePath() resolves symlinks (such as macOS /var -> /private/var) only
# for paths that exist. A file about to be written may not exist yet, so
# resolve its nearest existing parent folder and add the rest back.
resolve_path <- function(path) {
  path <- path.expand(path)
  if (file.exists(path)) {
    return(normalizePath(path, winslash = "/", mustWork = TRUE))
  }
  parent <- dirname(path)
  if (identical(parent, path)) return(path)
  file.path(resolve_path(parent), basename(path))
}

# The project folder: CLAUDE_PROJECT_DIR when Claude Code sets it, else the
# working folder from the hook input.
project_directory <- function(input) {
  directory <- Sys.getenv("CLAUDE_PROJECT_DIR")
  if (!nzchar(directory)) directory <- input$cwd %||% getwd()
  resolve_path(directory)
}

# An absolute, symlink-resolved version of the tool's file_path. Relative
# paths are taken from the hook input's working folder.
absolute_path <- function(file_path, input) {
  is_absolute <- startsWith(file_path, "/") || startsWith(file_path, "~") ||
    grepl("^[A-Za-z]:", file_path)
  if (!is_absolute) {
    file_path <- file.path(input$cwd %||% project_directory(input), file_path)
  }
  resolve_path(file_path)
}

# `absolute` relative to the project folder, or NA when it is outside.
project_relative_path <- function(absolute, input) {
  prefix <- paste0(sub("/+$", "", project_directory(input)), "/")
  if (!startsWith(absolute, prefix)) return(NA_character_)
  substring(absolute, nchar(prefix) + 1L)
}

# Where edited-but-unverified R files are listed: inside the git folder, so
# the list belongs to one clone or worktree and is never committed. NA when
# the project is not a git repository.
unverified_list_path <- function(project) {
  git_dir <- suppressWarnings(tryCatch(
    system2(
      "git", c("-C", shQuote(project), "rev-parse", "--absolute-git-dir"),
      stdout = TRUE, stderr = FALSE
    ),
    error = function(error) character()
  ))
  if (!is.null(attr(git_dir, "status")) || length(git_dir) != 1L ||
      !dir.exists(git_dir)) {
    return(NA_character_)
  }
  file.path(git_dir, "celldiver-dev", "unverified")
}
