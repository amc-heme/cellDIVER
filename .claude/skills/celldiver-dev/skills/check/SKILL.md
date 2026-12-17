---
name: check
description: Pre-PR check of a cellDIVER branch, judged the way CI judges it. fast runs the environment check, a roxygen drift check and verify against origin/main; browser adds a reinstall and the shinytest2 browser tests; full runs the whole suite with CI's rules plus R CMD build and R CMD check.
argument-hint: "[fast|browser|full]"
disable-model-invocation: true
---

# Check a branch before a PR

## Overview

`verify` is the inner loop; `check` is the outer loop. It covers the whole
branch (compared with `origin/main`) and uses CI's rules: skipped tests
count as failures. It never edits files; it reports what to fix. The mode is
`$ARGUMENTS`, and an empty argument means `fast`.

| Mode | Steps | Time |
| --- | --- | --- |
| `fast` | 1-3 | under a minute |
| `browser` | 1-4 | several minutes |
| `full` | 1-3, then 5-6 | 10+ minutes |

## When to Use

- Before opening or updating a PR, or before asking for review.
- After a rebase or merge from `main`.
- When the user asks whether a branch is ready.

## Core Concepts

Scripts: `${CLAUDE_SKILL_DIR}/scripts/` (this skill),
`${CLAUDE_SKILL_DIR}/../verify/scripts/verify.R` and
`${CLAUDE_SKILL_DIR}/../doctor/scripts/environment_check.R`. Run everything
from the repository root. If the user keeps cellDIVER's dependencies in a
separate library, prefix each command with `R_LIBS=<library>`. Run steps
that take minutes in the background, and keep going with the other steps.

### Steps

1. **Environment**:
   `Rscript "${CLAUDE_SKILL_DIR}/../doctor/scripts/environment_check.R" --quiet`.
   Stop and report if packages are missing or too old.
2. **Roxygen drift**: `git fetch origin main --quiet`, then
   `Rscript "${CLAUDE_SKILL_DIR}/scripts/document_check.R" --base origin/main`.
   Files labelled pre-existing drift are not caused by the branch; see the
   package-hygiene skill.
3. **Lint and fast tests for the whole branch**:
   `Rscript "${CLAUDE_SKILL_DIR}/../verify/scripts/verify.R" --base origin/main`.
4. **Browser tests** (`browser` mode): reinstall the working copy, because
   the fixture apps load the installed package, then run the browser tests
   with CI's rules:

   ```bash
   Rscript -e 'devtools::install(quick = TRUE, upgrade = "never")'
   Rscript "${CLAUDE_SKILL_DIR}/scripts/ci_tests.R" --filter browser
   ```

5. **Whole suite** (`full` mode): reinstall as in step 4, then run
   `Rscript "${CLAUDE_SKILL_DIR}/scripts/ci_tests.R"`. It fails on any
   failure, error, skip or empty run, as the required CI check does.
6. **Package build and check** (`full` mode), in a temporary folder so the
   repository stays clean:

   ```bash
   repository="$(pwd)"
   build_dir="$(mktemp -d)"
   (cd "$build_dir" &&
     R CMD build "$repository" --no-build-vignettes --no-manual &&
     _R_CHECK_FORCE_SUGGESTS_=false R CMD check cellDIVER_*.tar.gz \
       --no-manual --ignore-vignettes --no-tests)
   ```

   Compare the result with the baseline in the package-hygiene skill, and
   report only new ERRORs, WARNINGs or NOTEs.

### Report

Finish with a short table: each step, pass or fail, and the counts. Then
list what must be fixed before a PR, and note pre-existing problems
separately. If everything passes, suggest `/celldiver-dev:pr-prep`.
