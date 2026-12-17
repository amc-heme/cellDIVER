---
name: shiny-module
description: How cellDIVER Shiny modules are written and wired, with a ready-to-copy template. Use when creating or changing a module in R/module-*.R or R/config_app_module-*.R, adding inputs, outputs or reactive expressions, handling errors in server code, or connecting a module in run_cellDIVER() or run_config().
paths:
  - R/module-*.R
  - R/config_app_module-*.R
  - R/run_cellDIVER.R
  - R/run_config_app.R
---

# Shiny modules

## Overview

Each module is a pair of functions in `R/module-<name>.R`:
`<name>_ui(id, ...)` and `<name>_server(id, ...)`. The config app's modules
live in `R/config_app_module-<name>.R`. `templates/module-template.R` in this
skill is a complete, valid module that shows every pattern below; copy it
and rename `example_widget`.

The rules themselves are in `.github/copilot-instructions.md`: section 2.2
(roxygen, headers, 80 columns), 2.3 (names, parameters, `tryCatch`) and 2.4
(Shiny). This skill shows how they look in this codebase.

## When to Use

- Creating a module, or adding an input, output or reactive expression.
- Changing a module's parameters (every caller and the roxygen must change
  too).
- Handling an error that the user should see.
- Making a hidden output keep updating, or exposing values to browser tests.

## Core Concepts

### Structure

- **Roxygen on both functions** with `@noRd` (modules are internal), a
  description, and `@param` for every parameter.
- **Hanging definitions**: arguments one per line, closing `){` indented
  (see the template). New parameters are required by default.
- **Section headers** inside the server: `# 1. Title ####`, nested
  `## 1.1. Title ####`.
- **Same names in UI and server** for the same thing (`id`, `object`,
  `group_by`), and full English words: `metadata_variables`, not `md_vars`.

### IDs and namespaces

- UI: `ns <- NS(id)` and wrap every `inputId` and `outputId` in `ns()`.
- Server: refer to inputs and outputs without `ns()` (`input$group_by`).
  For UI built in the server (`renderUI`, `insertUI`), use `session$ns()`.
- From outside the module, IDs are `<module id>-<id>`: the browser tests read
  the exported value `dge_table` of module `object_dge` as
  `object_dge-dge_table`. Browser tests and `shinyjs` calls from a parent use
  that form.

### Reactive expressions

- Always label them, with `label` first:
  `reactive(label = glue("{id}: Count cells per group"), { ... })`.
  The same style appears in `R/module-manual_dimensions.R`.
- Guard with `req()`, not `tryCatch()`, when an input may be missing. Do not
  test whether a reactive expression is a function.
- Truthiness: an empty data frame is truthy and runs everything downstream;
  NULL is not. Return NULL to stop downstream work.
- Pass reactive expressions into modules (`object = object`), not unpacked
  values (`object = object()`). Unpack them inside the server.
- Return a value from a server only when the parent uses it.

### Errors and logging

User-facing errors use `error_handler()` (`R/error_handler.R`) inside
`tryCatch()`:

```r
error = function(err_cnd){
  log_info("Error in plots tab subsetting.")
  error_handler(
    session,
    err_cnd = err_cnd,
    error_list = error_list$subset_errors,
    source_reactive = "plots_s_sub, plots_tab module"
  )
}
```

- `error_list` is built in `run_cellDIVER()` (search for `## List of
  errors`) from `error_data(message, notification_ui, notification_id)`
  entries and passed down as a module argument. To give a new error a clear
  notification, add an `error_data()` entry to the right sub-list.
- Never write a `tryCatch()` that does nothing on error: log it with
  `log_info()`, `log_warn()` or `log_error()` (rlog) and re-throw, or call
  `error_handler()`.

### Outputs

- Shiny suspends outputs in hidden tabs and panels. When a hidden output
  must still update (it feeds a download, or other code reads it), call
  `outputOptions(output, "<output id>", suspendWhenHidden = FALSE)` after
  the output is assigned. See `R/module-corr_tab.R` and `R/run_cellDIVER.R`.
- Expose values that browser tests check with `exportTestValues()`; see
  `R/module-dge_tab.R` (`dge_table`, `filtered_dge_table`) and the testing
  skill.

### Changing a module's interface

1. Change the parameter in both functions and in their roxygen.
2. Find every caller: search for `<name>_server(` and `<name>_ui(` in `R/`
   and `tests/`.
3. Update module tests (`shiny::testServer()` `args`) and fixtures.
4. Run `/celldiver-dev:verify`.

### Single-cell data

Read data through `SCUBA::` functions; see the scuba-data-access skill.
