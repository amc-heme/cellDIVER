# cellDIVER: instructions for Claude Code

@.github/copilot-instructions.md

## Claude Code specifics

The conventions above are shared by every AI tool used on this repository.
Change conventions there, not in this file.

- The `celldiver-dev` plugin in `.claude/skills/celldiver-dev/` loads
  automatically when Claude Code starts from the repository root and the
  folder is trusted. Commands: `/celldiver-dev:verify`, `check`, `pr-prep`,
  `run-app` and `doctor`. Reference skills load when you work on modules, UI
  assets, data access, packaging or tests. Agents:
  `celldiver-dev:shiny-developer`, `code-reviewer` and `test-engineer`.
- After completing each conceptual change to R code (a fix, a step of a
  feature, a refactor), run `/celldiver-dev:verify` before reporting it
  done.
- Run R commands from the repository root. Put long runs (browser tests,
  the full suite, R CMD check) in the background.
- Never edit `NAMESPACE` or `man/` by hand: edit the roxygen comments in
  `R/` and run `devtools::document()`.
- Commit, push or open pull requests only when the user asks.
