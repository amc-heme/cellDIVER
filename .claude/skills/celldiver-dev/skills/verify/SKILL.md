---
name: verify
description: Lint the R lines you changed (the repo's .lintr rules plus undefined-object checks) and run the fast cellDIVER tests in one command. Use after finishing each conceptual change to R code (a bug fix, one step of a feature, a refactor), before telling the user the work is done, and whenever the end-of-turn note lists R files that have not passed verify.
argument-hint: "[--filter <regex> | --exclude <regex>] [--base <ref>] [--all-lines]"
---

# Verify a change

## Overview

`verify` is the inner loop for cellDIVER work. One command:

1. loads the package from the working copy (`pkgload::load_all()`),
2. lints only the lines changed since `HEAD`, plus untracked R files, with the
   repo's `.lintr` rules and, for files in `R/`, `object_usage_linter`
   (undefined or unused objects, which needs the loaded package),
3. runs every test file except `test-browser-*` (about 10 s, no Chrome), and
4. ends with **CLEAN**, **NOT CLEAN** or **PARTIAL**. Exit status 0 means
   clean.

A clean, complete run also clears the list behind the end-of-turn note
("N edited R files have not passed /celldiver-dev:verify yet").

## When to Use

- After a conceptual change is complete, not after every edit. The
  syntax-check hook already parses each edited R file.
- Before reporting work as done, and when the end-of-turn note lists files.
- Not for CI parity before a PR: use `/celldiver-dev:check`, which adds
  browser tests and `R CMD check` and counts skipped tests as failures.

## Core Concepts

### Run it

From the repository root (the script is
`.claude/skills/celldiver-dev/skills/verify/scripts/verify.R`):

```bash
Rscript "${CLAUDE_SKILL_DIR}/scripts/verify.R" $ARGUMENTS
```

| Option | Use |
| --- | --- |
| *(none)* | Lint uncommitted changes; run all non-browser tests |
| `--filter dge` | While iterating on one area, run only matching test files. Run once without it before reporting done |
| `--base origin/main` | Lint every line changed on the branch (run `git fetch` first) |
| `--all-lines` | Also show older lints in the changed files |
| `--no-tests`, `--no-lint` | Partial run; never clears the unverified list |

If cellDIVER's dependencies live in a separate R library, prefix the command
with `R_LIBS=<library>`. If the package does not load, run
`/celldiver-dev:doctor`.

### Read the results

- **Lints** print as `file:line:column: message [linter]`, for changed
  lines only. Fix them in the same change. Leave older lints on lines you
  did not touch for a separate cleanup.
- **`no visible binding for global variable 'x'`**: `x` is undefined, or it
  is a column name used by dplyr/ggplot2. Use `.data$x`, or add it to
  `globalVariables()` in `R/cellDIVER-imports.R`.
- **`local variable 'x' assigned but may not be used`**: remove it or use
  it.
- **A deliberate exception** gets `# nolint: <linter_name>.` on that line,
  with a comment saying why (`.github/copilot-instructions.md`, section 2.7).
- **"Roxygen comments changed"**: run `devtools::document()` and keep the
  `NAMESPACE` and `man/` changes in the same commit.
- **Tests** print one line per file, then failures and warnings without
  backtraces. Package `print()` output and messages are kept out of the
  summary. Everything is saved in `.git/celldiver-dev/verify-output.txt`.
- **Skipped tests** are listed but do not fail verify. CI fails on them, so
  look at the reason.

### Report back

Tell the user the result line and anything you could not fix. Do not report
a change as done while verify is NOT CLEAN unless the user agrees to leave
the remaining finding.
