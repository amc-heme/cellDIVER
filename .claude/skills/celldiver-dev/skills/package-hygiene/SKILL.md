---
name: package-hygiene
description: Keep cellDIVER a well-formed R package - imports and DESCRIPTION dependencies, roxygen-generated NAMESPACE and man/ pages, exports, NEWS.md, .Rbuildignore and R CMD check. Use when calling a function from another package, adding or upgrading a dependency, adding or documenting a function, changing what is exported, or editing DESCRIPTION, NEWS.md or R/cellDIVER-imports.R.
paths:
  - DESCRIPTION
  - NAMESPACE
  - NEWS.md
  - R/cellDIVER-imports.R
  - .Rbuildignore
---

# Package hygiene

## Overview

cellDIVER is an R package, so `R CMD check` and `devtools::document()` are
the ground truth. The NAMESPACE file and `man/*.Rd` are generated from
roxygen comments and are never edited by hand (a hook blocks it). The rules
are in `.github/copilot-instructions.md`, section 2.6.

## When to Use

- Calling a function from another package for the first time.
- Adding, removing or raising the minimum version of a dependency.
- Adding a function, documenting one, or changing what is exported.
- Writing the NEWS entry for a change.
- Adding a top-level file or folder.

## Core Concepts

### Imports

- **`@importFrom` in `R/cellDIVER-imports.R`**, grouped by package, for
  functions used unqualified: `#' @importFrom shiny observeEvent req`.
  Check that file before using a Shiny or dplyr function unqualified; a
  function missing there fails at run time with "could not find function".
- **Or qualify the call**: `pkg::fn()`. Every SCUBA call is written
  `SCUBA::fn()`.
- **No new whole-package `@import`.** The two in `R/plot_reduction.R`
  (rlang, Seurat) are legacy.
- **Column names used by dplyr or ggplot2** that look like undefined
  variables go in the `globalVariables()` list in `R/cellDIVER-imports.R`,
  or use `.data$column`.

### DESCRIPTION

| Field | What goes there |
| --- | --- |
| `Imports` | packages the app needs at run time; add `(>= x.y.z)` when a newer feature is required |
| `Remotes` | GitHub sources for Imports, written `github::amc-heme/<repo>`: SCUBA, scDE, presto (the amc-heme fork) and hextant |
| `Suggests` | optional packages (tests, Python support, profiling); guard every use |

Guard a Suggests package before use, as `R/require_python_support.R` does:

```r
if (!requireNamespace("reticulate", quietly = TRUE)) {
  stop("Reading .h5ad objects requires the 'reticulate' package. ",
       "Install it with install.packages(\"reticulate\").", call. = FALSE)
}
```

Bioconductor dependencies (edgeR, SingleCellExperiment,
SummarizedExperiment, HDF5Array) install with `BiocManager::install()`.
`/celldiver-dev:doctor` checks installed versions against DESCRIPTION.

### Roxygen, NAMESPACE and man/

1. Edit the roxygen comment (`#'`) above the function.
2. Run `devtools::document()`.
3. Commit the regenerated `NAMESPACE` and `man/` with the code change.

- DESCRIPTION records the roxygen2 version that generated `man/`
  (`Config/roxygen2/version`). An older local roxygen2 rewrites every page;
  doctor warns about this.
- `@export` only the user-facing API. Today that is `run_cellDIVER()`,
  `run_config()`, `generate_config_yaml()`, `relabel_axis()` and the
  `plot_*()`/`expr_plot()` functions. Internal functions use `@noRd` or
  `@keywords internal`; tests reach them with `cellDIVER:::name`.
- S3 methods use `@export` (with `@noRd`) so that roxygen writes
  `S3method()` lines; see the scuba-data-access skill.
- A parameter change means updating its `@param` and every caller
  (copilot-instructions section 2.3).

### NEWS.md

Add a bullet for every user-visible change under the development version
heading (`# cellDIVER 1.0.0.9000`), in the matching subsection:
`## New features`, `## Bug fixes`, `## Breaking change`, `## Dependencies`
or `## Testing`. Write it for users: what changed and how it affects them,
wrapped at 80 columns, with `*` as the bullet marker.

### Build hygiene

- New top-level files or folders that are not part of the package go in
  `.Rbuildignore` (as regular expressions, such as `^\.lintr$`), and in
  `.dockerignore` when the Docker build context should not see them.
- `R CMD build . --no-build-vignettes --no-manual` must succeed (CI runs it).
  `/celldiver-dev:check full` also runs `R CMD check` and compares the result
  with the baseline below.

### Known baseline (main, December 2026)

Pre-existing problems, so new ones stand out. Remove an entry when it is
fixed.

**roxygen2 drift.** The committed NAMESPACE and `man/` were written by
roxygen2 7.3.2, but DESCRIPTION records 8.1.0. Running `document()` with
8.1.0 rewrites NAMESPACE (`importFrom()` grouped per package), drops
`RoxygenNote` from DESCRIPTION, and qualifies links in
`generate_config_yaml.Rd`, `plot_feature.Rd`, `run_cellDIVER.Rd` and
`run_config.Rd`. Keep that churn out of unrelated changes; the check
skill's `document_check.R --base origin/main` labels it. One separate
"regenerate with roxygen2 8.1.0" commit would clear it.

**`R CMD check --no-manual --ignore-vignettes --no-tests`**: 1 ERROR,
5 WARNINGs, 3 NOTEs.

- ERROR, examples: the `plot_dot()` example calls `AML_h5ad()`, which does
  not exist.
- WARNING: non-portable file names (spaces) in
  `inst/www/Screenshots/config_documentation/`.
- WARNING: `htmltools::` and `rmarkdown::` are used but not declared in
  DESCRIPTION.
- WARNING: the `relabel_axis()` methods lack the generic's `...`.
- WARNING (two checks): `generate_config_yaml.Rd` documents `auto_config` and
  `HDF5_prefix`, which do not match the code, and the usage in
  `run_cellDIVER.Rd` lists `object` and `config_file` instead of the current
  arguments.
- NOTE: `.dockerignore`, `.editorconfig` and `.vscode` are not in
  `.Rbuildignore`.
- NOTE: the DESCRIPTION `Description` is not a complete sentence, and the
  LICENSE stub is not valid DCF.
- NOTE: partial argument matching, `icon =` for `icon_name` in
  `icon_notification_ui()` calls.
