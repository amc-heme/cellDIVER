---
name: pr-prep
description: Prepare a cellDIVER branch for a pull request - review the branch diff with the celldiver-dev code-reviewer agent, walk the pre-PR checklist (document(), lint, NEWS.md, tests, instructions), and draft commit messages and a PR description in the project's style. Never pushes or opens the PR without the user's go-ahead.
disable-model-invocation: true
---

# Prepare a pull request

## Overview

Turns a finished branch into a reviewable PR: a review of the diff, a
checklist, and drafts of the commit messages and PR description for the user
to approve. Nothing is pushed, and no PR is opened, until the user says so.

## When to Use

- The work on a branch is done and `/celldiver-dev:check full` passes, or
  its remaining failures are understood (some R CMD check problems already
  exist on main).
- Before asking teammates for review.

## Core Concepts

### 1. Gather the change

```bash
git fetch origin main --quiet
git log --oneline origin/main..HEAD
git diff --stat origin/main...HEAD
git status --short
```

If `/celldiver-dev:check full` has not run on the current state, suggest
running it first: `.github/copilot-instructions.md` asks for R CMD check
before opening a pull request (section 4.3), and `full` is the mode that
runs it.

### 2. Review

Start the `celldiver-dev:code-reviewer` agent on `origin/main...HEAD`, plus
uncommitted changes if there are any. Pass on its findings ranked by
severity, separate new problems from pre-existing ones, and offer to fix the
new ones.

### 3. Checklist

- [ ] `document_check.R` (from the check skill) shows no changes caused by
      the branch, and generated `NAMESPACE` and `man/` changes are committed.
- [ ] `verify --base origin/main` is CLEAN.
- [ ] A test covers each fix or feature, in the right tier (testing skill).
- [ ] NEWS.md has a bullet for every user-visible change (package-hygiene
      skill).
- [ ] If a convention changed, `.github/copilot-instructions.md` says so.
- [ ] No debugging leftovers: `browser()`, stray `print()` or `cat()`,
      temporary files, commented-out experiments.
- [ ] No secrets, credentials or large data files in the diff.

### 4. Commit messages

Imperative mood, a plain-English sentence, an optional `Area:` prefix, and
no trailing period. Examples from this repository:

- `Browser tests: confirm every value the server holds after setting an input`
- `Subset filters: refuse to save a categorical filter with no values`
- `Point the scDE remote back at main, where edgeR pseudobulk merged`

Add a body when the reason is not obvious. Wrap it at 72 columns.

### 5. PR description

```markdown
## Why
<the problem or goal; link the issue, for example "Closes #123">

## What changed
<the main changes, grouped by area>

## How it was verified
<verify and check results, browser tests, manual checks in the app>

## Merge order / follow-ups
<dependencies on SCUBA/scDE/hextant PRs, Remotes changes, deferred work>
```

Show the drafts to the user. Push the branch and run `gh pr create` only
after they approve.
