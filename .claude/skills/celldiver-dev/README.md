# celldiver-dev: Claude Code plugin for cellDIVER development

Skills, agents and hooks that help Claude Code work on cellDIVER the way the
team does. The conventions themselves live in
[`.github/copilot-instructions.md`](../../../.github/copilot-instructions.md),
which every AI tool used on this repository reads. Claude Code loads it
through the repository's [`CLAUDE.md`](../../../CLAUDE.md). The plugin adds
cellDIVER-specific workflows on top.

## What is in it

### Skills (`/celldiver-dev:<name>`)

| Skill | What it does | Invoked by |
| --- | --- | --- |
| `verify` | Lints the changed lines (`.lintr` plus undefined-object checks) and runs the non-browser tests (about 10 s) | Claude after each conceptual change, or you |
| `check` | Pre-PR check with CI's rules: `fast`, `browser` or `full` (adds R CMD build and check) | you |
| `pr-prep` | Review with the code-reviewer agent, checklist, draft commits and PR text | you |
| `run-app` | Starts the browser or config app with the test dataset; screenshots; stops it | Claude or you |
| `doctor` | Checks R packages against DESCRIPTION, tools and Chrome; explains fixes | Claude or you |
| `shiny-module` | Module patterns and a template | Claude, when working in module files |
| `ui-assets` | CSS/JS loading and comments; WCAG contrast checker | Claude, in `inst/css`, `inst/js` |
| `scuba-data-access` | SCUBA functions, object classes, S3 methods, Python/Julia | Claude, in `R/methods-*.R` and loaders |
| `package-hygiene` | Imports, DESCRIPTION, roxygen, NEWS, R CMD check baseline | Claude, in DESCRIPTION and imports |
| `testing` | Test tiers, helpers, commands, CI debugging | Claude, in `tests/` |

### Agents (`celldiver-dev:<name>`)

- `shiny-developer`: implements changes in `R/` and `inst/`, then verifies.
- `code-reviewer`: read-only review of a diff with cited, ranked findings.
- `test-engineer`: writes tests in the right tier and diagnoses CI failures.

### Hooks

| When | What | Cost |
| --- | --- | --- |
| Before Claude edits a file | Blocks hand edits to `NAMESPACE` and `man/*.Rd` and points to `devtools::document()` | R starts only if the edit mentions them |
| After Claude edits an `.R` file | `parse()` syntax check; errors go to Claude. Adds the file to the unverified list | ~0.2 s, R files only |
| End of each turn | If edited R files have not passed `verify`, shows you a one-line note. Never blocks | bash and git, milliseconds |
| Session start | Silent unless packages are missing or older than DESCRIPTION requires, devtools/lintr/roxygen2 are missing, or Chrome is not found | ~0.3 s |

The unverified list lives in `.git/celldiver-dev/`, so it belongs to your
clone and is never committed. Linting is not a per-edit hook: hooks fire on
fixed events, but the right moment to lint is when a conceptual change is
complete. Claude decides that and runs `verify`; the end-of-turn note
covers the times it forgets.

## Using it

The plugin loads automatically from this folder for anyone who:

1. clones the repository,
2. starts Claude Code **from the repository root**, and
3. accepts the folder-trust prompt.

There is no install step, and the plugin always matches the branch you have
checked out. `/plugin` lists it as `celldiver-dev@skills-dir`.

Requirements: bash, git, and R with `jsonlite`. The skills also use
`devtools`, `testthat`, `lintr` and `roxygen2`, and browser tests need Chrome
or Chromium. Run `/celldiver-dev:doctor` to see what is missing. Machines
without R get no hook errors; the R hooks do nothing there.

A typical loop: make a change → Claude runs `/celldiver-dev:verify` → repeat
→ you run `/celldiver-dev:check` → `/celldiver-dev:pr-prep`.

## Changing the plugin

```bash
# after editing anything here, in Claude Code:
/reload-plugins
# validate the manifest and components (CI runs the same):
claude plugin validate .claude/skills/celldiver-dev --strict
# hook tests (bash, git, R with jsonlite):
bash .claude/skills/celldiver-dev/hooks/tests/run_tests.sh
```

The **Claude plugin** workflow (`.github/workflows/claude-plugin.yaml`) runs
both checks on pull requests that touch the plugin, `CLAUDE.md`, `.lintr` or
`.github/copilot-instructions.md`. It also checks that lintr can load `.lintr`
and that the files `CLAUDE.md` imports exist. It pins the Claude Code release
it validates with (`CLAUDE_CODE_VERSION`); raise it when the team upgrades.

### Authoring rules

- **Conventions go in `.github/copilot-instructions.md`**, not in skills.
  Skills show how those rules apply in this codebase and link to the
  section. Change a convention there so that every tool sees it.
- **Skills**: one folder per skill with a `SKILL.md` containing `name` and a
  `description` that says when to use it (plus `paths`,
  `disable-model-invocation` or `argument-hint` where useful). Body sections:
  Overview, When to Use, Core Concepts. Stay under 500 lines. Put helper
  code in `scripts/` and starting points in `templates/`, and refer to them
  with `${CLAUDE_SKILL_DIR}`.
- **Agents**: frontmatter `name`, `description`, `model: inherit` and
  `skills`; body sections Purpose, Capabilities, Behavioral Traits,
  Knowledge Base, Example Interactions.
- **Hooks**: R or bash only (no jq or node), fast, and silent on success.
  Exit 0 when a tool is missing. Every hook change needs a case in
  `hooks/tests/run_tests.sh`.
- **Scripts**: base R where possible, full-word names, 80 columns, and
  usage at the top of the file.
- No `SKILL.md` or `CLAUDE.md` at the plugin root: a root `SKILL.md` would
  load as a bare `/celldiver-dev` skill, and `validate --strict` rejects a
  plugin `CLAUDE.md`.
- The repository is public: no internal links, credentials or personal
  data.
- Bump `version` in `.claude-plugin/plugin.json` when behaviour changes.
  It only matters if the plugin is ever distributed through a marketplace.

## Distribution options

**Current: loaded in place from `.claude/skills/`.**

- Pros: no install; always matches the checked-out branch, so plugin changes
  can be reviewed and tried in the same PR; no extra files.
- Cons: works only inside this repository; Claude Code must start from the
  repository root; needs folder trust; no version pinning.

**Alternative for later: an in-repository marketplace.** Add
`.claude-plugin/marketplace.json` at the repository root listing this plugin
with source `./.claude/skills/celldiver-dev`, plus `extraKnownMarketplaces`
and `enabledPlugins` in `.claude/settings.json`.

- Pros: install at user scope, so the plugin is also available when working
  in SCUBA, scDE or hextant; versioned releases (`claude plugin tag`); the
  standard `claude plugin update` flow.
- Cons: one `claude plugin install` per developer; installs from `main`, not
  your branch, so plugin changes cannot be tried before they merge; no
  automatic updates by default; the whole repository (about 150 MB) is
  copied into the plugin cache. It must not be combined with in-place
  loading, or the plugin loads twice; move the folder out of
  `.claude/skills/` when switching.
