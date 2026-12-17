---
name: testing
description: cellDIVER's test tiers (unit, Shiny module with shiny::testServer, browser with shinytest2 and Chrome, Julia-gated), their helpers and fixtures, how to run each, and how the required "cellDIVER tests" CI check judges them. Use when writing or fixing tests in tests/testthat, deciding which tier a test belongs to, running browser tests, or debugging a failing CI run.
paths:
  - tests/**
---

# Testing

## Overview

The suite uses testthat (edition 3) and lives in `tests/testthat/`. There
are four tiers, from fastest to slowest. The required CI check
**cellDIVER tests** runs all of them and fails on failures, errors, skipped
tests and empty runs. The README's "Automated testing" section is the
user-facing description.

## When to Use

- Adding a test for a fix or feature, or deciding which tier fits.
- Running browser tests, or a test that needs Julia.
- A test fails locally or in CI.

## Core Concepts

### Tiers

| Tier | Files | What it uses | Speed |
| --- | --- | --- | --- |
| Unit | `test-unit-*.R`, plus `test-dge-method-selection.R`, `test-dge-error-ui.R`, `test-edger-subset-filtering.R`, `test-configured-genes-assay.R` | plain functions; tiny objects from `helper-unit-fixtures.R` | seconds |
| Module | `test-module-*.R` | `shiny::testServer()` on a module's server function | seconds |
| Browser | `test-browser-*.R` | shinytest2 and Chrome against the apps in `tests/testthat/apps/` | minutes |
| Julia | `test-scuba-source.R` | SCUBA's Julia engine; registers tests only when `CELLDIVER_TEST_JULIA=true` | slow first start |

Choose the fastest tier that can show the behaviour: a pure function gets a
unit test; reactive logic gets a module test; a browser test is for what
only a browser shows (rendering, JavaScript, input round trips, downloads).

### Running tests

| Goal | Command (from the repo root) |
| --- | --- |
| After a change | `/celldiver-dev:verify` (lint plus every non-browser test, about 10 s) |
| One file or area | `Rscript -e 'devtools::test(filter = "module-dge")'` |
| Browser tests | reinstall first (below), then `Rscript -e 'devtools::test(filter = "browser")'` |
| Julia tests | `CELLDIVER_TEST_JULIA=true Rscript -e 'devtools::test(filter = "scuba-source")'` |
| Everything, judged like CI | `/celldiver-dev:check full` |

Set `NOT_CRAN=true`, as CI does. Browser tests and the full suite take
several minutes, so run them in the background.

**Reinstall before browser tests.** The fixture apps call
`library(cellDIVER)`, so they run the installed copy, not your working copy:

```bash
Rscript -e 'devtools::install(quick = TRUE, upgrade = "never")'
```

### Fixtures

- `helper-unit-fixtures.R`: `unit_single_cell_object()` (a 3 gene x 6 cell
  Seurat object), `unit_single_cell_experiment()`,
  `unit_load_configuration()` (round-trips a configuration through
  `cellDIVER:::load_config()`) and `unit_pseudobulk_object()`.
- `inst/extdata/test_dataset.rds` with `test_dataset_config.yaml`: the
  dataset the browser apps load.
- Keep fixtures tiny and built in code. Never use external datasets or the
  network.

### Module tests

```r
shiny::testServer(
  cellDIVER:::subset_summary_server,
  args = list(
    object = object_reactive,
    category_labels = category_labels,
    unique_metadata = unique_metadata
  ),
  {
    session$flushReact()
    expect_identical(output$selected_cell_type, "All")
  }
)
```

Pass reactive arguments as `reactive()` or `reactiveVal()`, set inputs with
`session$setInputs()`, and call `session$flushReact()` before reading
outputs.

### Browser tests

Use the helpers in `helper-browser.R` rather than raw shinytest2 calls:

- `browser_app(name, fixture = "cellDIVER")` starts an app (fixed seed,
  1440x1000 window) and saves logs and a screenshot to
  `tests/testthat/apps/<fixture>/tests/artifacts/<name>/` (gitignored).
- `browser_set(app, input, value)` sets an input **and confirms the server
  received it**. `browser_set_feature()` handles server-side selectize
  menus, which can otherwise race.
- `browser_open_tab()`, `browser_click()`, `browser_expand_panel()`,
  `browser_filter()`, `browser_plot()`, `browser_download()`,
  `browser_svg()`, `browser_point_count()` and `browser_expect_dge()`
  (checks a DGE table against `scDE::run_dge()`) cover the common steps.
- Values exposed with `exportTestValues()` are read as
  `app$get_value(export = "<module id>-<name>")`.

### Writing tests

- Name tests as sentences about behaviour:
  `test_that("configured thresholds retain feature order and numeric values", ...)`.
- One behaviour per test. Assert exact values (`expect_identical()`) rather
  than snapshots.
- Every skip fails CI. Do not add `skip()` calls for missing tools. A suite
  that needs an optional engine registers its tests only when enabled, as
  `test-scuba-source.R` does.
- A bug fix gets a test that fails without the fix.

### CI failures

```bash
gh run list --workflow tests.yaml --branch "$(git branch --show-current)" --limit 3
gh run view <run id> --log-failed
gh run download <run id> -n test-results -D /tmp/test-results
```

The `test-results` artifact (kept 14 days) holds `junit.xml` and the browser
artifacts (`logs.csv`, `screenshot.png`) for each scenario. Read the
screenshot to see what the browser showed when a step failed.
