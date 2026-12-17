---
name: doctor
description: Check that this machine can develop and test cellDIVER - R packages against the versions DESCRIPTION requires, devtools, lintr and roxygen2, Chrome for browser tests, and optional Python and Julia support - and explain how to fix what is missing. Use when devtools::load_all() or tests fail with missing or outdated packages, when the session-start note reports setup problems, or when setting up a new machine.
---

# Development environment check

## Overview

`scripts/environment_check.R` compares the R library with DESCRIPTION and
looks for the tools the celldiver-dev skills use. It uses only base R and
loads no packages, so it works even when cellDIVER cannot load. A
session-start hook runs the same script quietly and shows a one-line note
only when something is wrong.

## When to Use

- The session-start note says "celldiver-dev setup: ...".
- `devtools::load_all()`, verify or tests fail with "there is no package
  called ...", or with "namespace ... is required" version errors.
- Setting up a new machine, or after upgrading R.

## Core Concepts

### Run it

```bash
Rscript "${CLAUDE_SKILL_DIR}/scripts/environment_check.R"
```

`--quiet` prints only problems. Unlike the hook, this reads the user's
`.Rprofile`, so libraries configured there are included. If cellDIVER's
dependencies live in a separate library, run it with `R_LIBS=<library>`.

### What it checks

| Check | Counts as a problem when |
| --- | --- |
| Imports | a package is missing or older than its `(>= x)` floor |
| Suggests | testthat, shinytest2 or withr is missing, or any Suggests package is older than its floor |
| Tools | devtools, lintr or roxygen2 is missing, or roxygen2 is older than `Config/roxygen2/version` |
| Chrome | no Chrome or Chromium, and `CHROMOTE_CHROME` is not set (browser tests need it) |
| Optional | reported, never a problem: other Suggests (anndata, reticulate, ...), Julia |

### Fixing problems

The report gives a fix per package: `remotes::install_github("amc-heme/<repo>")`
for the GitHub dependencies (SCUBA, scDE, presto, hextant),
`BiocManager::install()` for Bioconductor packages (edgeR,
SingleCellExperiment, SummarizedExperiment, HDF5Array), and
`install.packages()` for CRAN. To install everything at once, from the repo
root in R:

```r
remotes::install_deps(dependencies = TRUE, repos = BiocManager::repositories())
```

Installing changes the user's R library. Show the commands and ask before
running them, and never upgrade packages in a library the user has not
pointed you to.

### Optional pieces

- **Python** (AnnData/MuData objects in memory): reticulate and anndata,
  plus a Python environment with anndata.
- **Julia** (file-backed `.h5ad`/`.h5mu`): Julia on `PATH`; SCUBA installs
  its Julia packages on first use. `SCUBA::scuba_julia_available()` reports
  whether the engine starts.
