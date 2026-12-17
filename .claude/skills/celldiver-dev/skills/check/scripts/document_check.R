# Would devtools::document() change NAMESPACE, DESCRIPTION or man/? Runs
# roxygen2 on a temporary copy of the working tree, so nothing in the
# repository changes, and compares the result with the files you have.
#
#   Rscript document_check.R [--base <ref>]
#
# With --base (for example origin/main), each file that would change is also
# checked on that base: a file that document() would change there too is
# pre-existing drift (for example, output from an older roxygen2), not
# something your change caused.
#
# Exit status 0: nothing would change. 1: document() would change files.

`%||%` <- function(x, y) if (is.null(x)) y else x

run_git <- function(root, ...) {
  arguments <- vapply(c("-C", root, ...), shQuote, character(1))
  output <- suppressWarnings(
    system2("git", arguments, stdout = TRUE, stderr = FALSE)
  )
  if (!is.null(attr(output, "status"))) return(NULL)
  output
}

generated_files <- function(directory) {
  files <- c("NAMESPACE", "DESCRIPTION",
             file.path("man", list.files(file.path(directory, "man"),
                                         pattern = "[.]Rd$")))
  files[file.exists(file.path(directory, files))]
}

# Copy files listed by git (tracked plus untracked, not ignored) to a new
# temporary folder, run roxygen2 there, and return the files that differ
# from the copy's starting point.
changed_by_document <- function(source_directory, file_list) {
  copy <- tempfile("document-check-")
  dir.create(copy)
  for (file in file_list) {
    target <- file.path(copy, file)
    dir.create(dirname(target), recursive = TRUE, showWarnings = FALSE)
    file.copy(file.path(source_directory, file), target)
  }
  before <- generated_files(copy)
  before_text <- lapply(file.path(copy, before), readLines, warn = FALSE)
  names(before_text) <- before
  suppressMessages(suppressWarnings(
    utils::capture.output(roxygen2::roxygenise(copy), type = "output")
  ))
  after <- generated_files(copy)
  changed <- vapply(union(before, after), function(file) {
    !identical(before_text[[file]] %||% character(),
               if (file.exists(file.path(copy, file))) {
                 readLines(file.path(copy, file), warn = FALSE)
               } else {
                 character()
               })
  }, logical(1))
  union(before, after)[changed]
}

main <- function(arguments) {
  base <- NULL
  if (length(arguments) == 2L && arguments[[1]] == "--base") {
    base <- arguments[[2]]
  } else if (length(arguments) > 0L) {
    stop("Usage: Rscript document_check.R [--base <ref>]", call. = FALSE)
  }
  root <- run_git(getwd(), "rev-parse", "--show-toplevel")
  if (length(root) != 1L) stop("Run this inside the repository.", call. = FALSE)

  working_files <- run_git(
    root, "ls-files", "--cached", "--others", "--exclude-standard"
  )
  working_files <- working_files[file.exists(file.path(root, working_files))]
  changed <- changed_by_document(root, working_files)
  if (length(changed) == 0L) {
    cat("document(): NAMESPACE, DESCRIPTION and man/ are up to date.\n")
    return(0L)
  }

  drift <- character()
  if (!is.null(base)) {
    merge_base <- run_git(root, "merge-base", base, "HEAD")
    if (length(merge_base) == 1L) {
      base_copy <- tempfile("document-base-")
      dir.create(base_copy)
      archive <- tempfile(fileext = ".tar")
      run_git(root, "archive", "--output", archive, merge_base)
      utils::untar(archive, exdir = base_copy)
      base_files <- run_git(base_copy, "ls-files") %||%
        list.files(base_copy, recursive = TRUE, all.files = TRUE)
      drift <- intersect(changed, changed_by_document(base_copy, base_files))
    } else {
      cat(sprintf("Could not find the merge base with %s; skipped.\n", base))
    }
  }

  cat("document() would change these files:\n")
  for (file in changed) {
    cat(sprintf(
      "  %s%s\n", file,
      if (file %in% drift) "  (changes on the base too: pre-existing drift)"
      else ""
    ))
  }
  caused <- setdiff(changed, drift)
  if (length(caused) > 0L && !is.null(base)) {
    cat("Run devtools::document() and commit the files without the",
        "drift label with your change.\n")
  } else if (length(caused) == 0L) {
    cat("All of it is pre-existing drift. Leave it out of this change,",
        "or regenerate everything in a separate commit if the user agrees.\n")
  }
  1L
}

quit(save = "no", status = main(commandArgs(trailingOnly = TRUE)))
