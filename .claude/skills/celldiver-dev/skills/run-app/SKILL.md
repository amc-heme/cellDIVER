---
name: run-app
description: Start cellDIVER's browser app or config app from the working copy with the bundled test dataset, wait until it serves, take screenshots with headless Chrome, and stop it afterwards. Use when asked to run, open, start or screenshot the app, to confirm a UI change works in the real app, or for the manual end-to-end check before a PR.
argument-hint: "[browser|config]"
---

# Run the app

## Overview

`scripts/run_app.R` loads the package from the working copy
(`pkgload::load_all()`, no reinstall) and starts one of the two apps with
`inst/extdata/test_dataset.rds` and its configuration:

| App | Function | Port |
| --- | --- | --- |
| `browser` (default) | `run_cellDIVER(..., dev_mode = TRUE)` | 4848 |
| `config` | `run_config()` | 4849 |

`scripts/screenshot.R` captures a running app with headless Chrome (the
same Chrome the browser tests use) once Shiny is idle.

## When to Use

- The user asks to run, open or see the app.
- Confirming that a UI, CSS or JavaScript change looks and works right.
- The manual end-to-end check before a PR (copilot-instructions section 4.1).

## Core Concepts

### Start, wait, look, stop

1. Start the app as a background task (it runs until stopped):

   ```bash
   Rscript "${CLAUDE_SKILL_DIR}/scripts/run_app.R" browser
   ```

   Options: `config`, `--port <n>`, `--object <path>`, `--config <path>`.
   If cellDIVER's dependencies live in a separate library, prefix the
   command with `R_LIBS=<library>`.

2. Wait until it serves. Loading takes 10-30 s:

   ```bash
   for attempt in $(seq 1 60); do
     curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:4848 | grep -q 200 && break
     sleep 1
   done
   ```

   If it never answers, read the background task's output: the usual causes
   are a package that does not load (run `/celldiver-dev:doctor`) or a port
   already in use.

3. Look at it:

   ```bash
   Rscript "${CLAUDE_SKILL_DIR}/scripts/screenshot.R" http://127.0.0.1:4848 /tmp/celldiver-browser.png
   ```

   Then read the PNG. To check a specific state (a tab, a plot, a DGE
   result), drive the app with shinytest2 against the running URL, or write
   a browser test (testing skill) if the check should be repeatable.

4. Give the user the URL (`http://127.0.0.1:4848`) if they want to use the
   app themselves.

5. Stop the app when you are done, using the ID of the background task you
   started. Stop only processes you started.

### Manual end-to-end check

1. Config app: the interface loads and the preview plots render.
2. Browser app: DimPlot and FeaturePlot render on the Plots tab.
3. Differential expression runs (marker identification, and a two-group
   comparison).
4. Subsetting works, and resetting the subset restores all cells.

Report what you checked and what you saw, with screenshots of anything that
looks wrong.
