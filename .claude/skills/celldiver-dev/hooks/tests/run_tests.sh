#!/usr/bin/env bash
# Tests for the celldiver-dev hooks.
#
#   bash .claude/skills/celldiver-dev/hooks/tests/run_tests.sh
#
# Each test feeds a fixture from fixtures/ to the hook command configured in
# hooks/hooks.json. The hooks run against a throwaway git repository in a
# temporary folder, which is deleted at the end. Needs bash, git, and Rscript
# with the jsonlite package. Exits 1 if any test fails.

tests_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
plugin_root="$(cd "$tests_dir/../.." && pwd)"
fixtures_dir="$tests_dir/fixtures"

for tool in git Rscript; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "run_tests.sh needs $tool on PATH" >&2
    exit 1
  fi
done
if ! Rscript --no-init-file \
  -e 'quit(status = !requireNamespace("jsonlite", quietly = TRUE))'; then
  echo "run_tests.sh needs the jsonlite R package" >&2
  exit 1
fi

# 1. Throwaway project ####
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT
project="$work_dir/project"
outside="$work_dir/outside"
mkdir -p "$project/R" "$project/man" "$project/tests/testthat" \
  "$outside" "$work_dir/empty-bin"

project_git() {
  git -C "$project" \
    -c user.name=hook-test -c user.email=hook-test@example.invalid \
    -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"
}

cat > "$project/DESCRIPTION" <<'EOF'
Package: hooktest
Version: 0.0.1
Imports:
    jsonlite,
    utils
EOF
printf 'export(run_cellDIVER)\n' > "$project/NAMESPACE"
printf '\\name{existing}\n\\title{Existing}\n' > "$project/man/existing.Rd"
cat > "$project/R/example.R" <<'EOF'
# Regenerate NAMESPACE with devtools::document()
example_function <- function(x) {
  x + 1
}
EOF
printf '# Example\n' > "$project/README.md"
printf 'value <- 1\n' > "$outside/scratch.R"
project_git init -q
project_git add -A
project_git commit -q -m "Initial commit"

export CLAUDE_PLUGIN_ROOT="$plugin_root"
export CLAUDE_PROJECT_DIR="$project"
unverified_list="$(git -C "$project" rev-parse --absolute-git-dir)/celldiver-dev/unverified"

# 2. Helpers ####
# The command configured for an event in hooks.json (first entry).
hook_command() {
  Rscript --no-init-file -e '
    arguments <- commandArgs(trailingOnly = TRUE)
    hooks <- jsonlite::fromJSON(arguments[1], simplifyVector = FALSE)$hooks
    cat(hooks[[arguments[2]]][[1]]$hooks[[1]]$command)
  ' "$plugin_root/hooks/hooks.json" "$1"
}

guard_command="$(hook_command PreToolUse)"
check_command="$(hook_command PostToolUse)"
stop_command="$(hook_command Stop)"
session_command="$(hook_command SessionStart)"
for name in guard_command check_command stop_command session_command; do
  if [ -z "${!name}" ]; then
    echo "Could not read $name from hooks/hooks.json" >&2
    exit 1
  fi
done

# run_hook <fixture> <command>: runs a hook command with the fixture on
# stdin. Sets status, stdout_text and stderr_text.
run_hook() {
  sed -e "s|__PROJECT__|$project|g" -e "s|__OUTSIDE__|$outside|g" \
    "$fixtures_dir/$1" > "$work_dir/input.json"
  bash -c "$2" < "$work_dir/input.json" \
    > "$work_dir/stdout" 2> "$work_dir/stderr"
  status=$?
  stdout_text="$(cat "$work_dir/stdout")"
  stderr_text="$(cat "$work_dir/stderr")"
}

passed=0
failed=0
pass() {
  passed=$((passed + 1))
  printf 'ok    %s\n' "$1"
}
fail() {
  failed=$((failed + 1))
  printf 'FAIL  %s\n' "$1"
  printf '      exit status: %s\n' "$status"
  [ -n "$stdout_text" ] && printf '      stdout: %s\n' "$stdout_text"
  [ -n "$stderr_text" ] && printf '      stderr: %s\n' "$stderr_text"
}
contains() {
  case "$1" in *"$2"*) return 0 ;; *) return 1 ;; esac
}
listed() {
  [ -f "$unverified_list" ] && grep -Fxq -- "$1" "$unverified_list"
}
is_json() {
  printf '%s' "$1" | Rscript --no-init-file -e '
    text <- paste(readLines(file("stdin"), warn = FALSE), collapse = "\n")
    quit(status = if (isTRUE(jsonlite::validate(text))) 0L else 1L)
  '
}

# 3. PreToolUse: guard roxygen-generated files ####
run_hook pre_edit_namespace.json "$guard_command"
if [ "$status" -eq 2 ] && contains "$stderr_text" "NAMESPACE" &&
  contains "$stderr_text" "devtools::document()"; then
  pass "Edit NAMESPACE is blocked with a pointer to document()"
else
  fail "Edit NAMESPACE is blocked with a pointer to document()"
fi

run_hook pre_edit_namespace_relative.json "$guard_command"
if [ "$status" -eq 2 ]; then
  pass "Edit NAMESPACE given as a relative path is blocked"
else
  fail "Edit NAMESPACE given as a relative path is blocked"
fi

run_hook pre_write_man_rd.json "$guard_command"
if [ "$status" -eq 2 ] && contains "$stderr_text" "man/new_topic.Rd"; then
  pass "Write man/new_topic.Rd is blocked"
else
  fail "Write man/new_topic.Rd is blocked"
fi

run_hook pre_write_nested_rd.json "$guard_command"
if [ "$status" -eq 0 ] && [ -z "$stderr_text" ]; then
  pass "An .Rd file outside the top-level man/ folder is allowed"
else
  fail "An .Rd file outside the top-level man/ folder is allowed"
fi

run_hook pre_edit_r_file.json "$guard_command"
if [ "$status" -eq 0 ] && [ -z "$stderr_text" ]; then
  pass "Editing an R file that mentions NAMESPACE is allowed"
else
  fail "Editing an R file that mentions NAMESPACE is allowed"
fi

printf 'not json, but it mentions NAMESPACE' > "$work_dir/input.json"
bash -c "$guard_command" < "$work_dir/input.json" \
  > "$work_dir/stdout" 2> "$work_dir/stderr"
status=$?
stdout_text="$(cat "$work_dir/stdout")"
stderr_text="$(cat "$work_dir/stderr")"
if [ "$status" -eq 0 ]; then
  pass "Input that is not JSON is allowed, not an error"
else
  fail "Input that is not JSON is allowed, not an error"
fi

# 4. PostToolUse: syntax check and the unverified-edits list ####
sed -i.bak 's/x + 1/x + 2/' "$project/R/example.R" && rm "$project/R/example.R.bak"
run_hook post_edit_valid_r.json "$check_command"
if [ "$status" -eq 0 ] && [ -z "$stderr_text" ] && listed "R/example.R"; then
  pass "A valid R edit passes silently and is listed as unverified"
else
  fail "A valid R edit passes silently and is listed as unverified"
fi

run_hook post_edit_valid_r.json "$check_command"
if [ "$(grep -Fxc -- "R/example.R" "$unverified_list")" -eq 1 ]; then
  pass "A file edited twice is listed once"
else
  fail "A file edited twice is listed once"
fi

printf 'broken_function <- function(x) {\n  x + \n' > "$project/R/broken.R"
run_hook post_write_broken_r.json "$check_command"
if [ "$status" -eq 2 ] && contains "$stderr_text" "R/broken.R" &&
  contains "$stderr_text" "unexpected" && listed "R/broken.R"; then
  pass "An R syntax error is reported to Claude (exit 2)"
else
  fail "An R syntax error is reported to Claude (exit 2)"
fi

run_hook post_edit_markdown.json "$check_command"
if [ "$status" -eq 0 ] && [ -z "$stderr_text" ] && ! listed "README.md"; then
  pass "A non-R edit is ignored"
else
  fail "A non-R edit is ignored"
fi

run_hook post_edit_outside_project.json "$check_command"
if [ "$status" -eq 0 ] && ! grep -Fq "scratch.R" "$unverified_list"; then
  pass "An R file outside the project is not listed"
else
  fail "An R file outside the project is not listed"
fi

# 5. Stop: note about unverified edits ####
printf 'odd_name <- TRUE\n' > "$project/R/with space.R"
printf 'R/with space.R\n' >> "$unverified_list"
run_hook stop.json "$stop_command"
if [ "$status" -eq 0 ] && is_json "$stdout_text" &&
  contains "$stdout_text" '"systemMessage"' &&
  contains "$stdout_text" "3 edited R files" &&
  contains "$stdout_text" "R/example.R" &&
  contains "$stdout_text" "R/broken.R" &&
  contains "$stdout_text" "R/with space.R"; then
  pass "Unverified edits produce a JSON note for the user"
else
  fail "Unverified edits produce a JSON note for the user"
fi

project_git add R/example.R
project_git commit -q -m "Change example"
rm "$project/R/broken.R" "$project/R/with space.R"
run_hook stop.json "$stop_command"
if [ "$status" -eq 0 ] && [ -z "$stdout_text" ] && [ ! -e "$unverified_list" ]; then
  pass "Committed or removed files are dropped, and the note stops"
else
  fail "Committed or removed files are dropped, and the note stops"
fi

run_hook stop.json "$stop_command"
if [ "$status" -eq 0 ] && [ -z "$stdout_text" ]; then
  pass "No unverified edits: no note"
else
  fail "No unverified edits: no note"
fi

# 6. SessionStart: environment check ####
run_hook session_start.json "$session_command --skip tools,chrome"
if [ "$status" -eq 0 ] && [ -z "$stdout_text" ]; then
  pass "Environment check is silent when requirements are met"
else
  fail "Environment check is silent when requirements are met"
fi

cat > "$project/DESCRIPTION" <<'EOF'
Package: hooktest
Version: 0.0.1
Imports:
    jsonlite (>= 0.1),
    celldiverdevmissingpkg (>= 1.0),
    utils (>= 999.0)
EOF
run_hook session_start.json "$session_command --skip tools,chrome"
if [ "$status" -eq 0 ] && is_json "$stdout_text" &&
  contains "$stdout_text" '"systemMessage"' &&
  contains "$stdout_text" '"additionalContext"' &&
  contains "$stdout_text" "celldiverdevmissingpkg" &&
  contains "$stdout_text" "utils"; then
  pass "Environment check reports missing and outdated packages as JSON"
else
  fail "Environment check reports missing and outdated packages as JSON"
fi

# 7. Machines without R ####
sed -e "s|__PROJECT__|$project|g" "$fixtures_dir/pre_edit_namespace.json" \
  > "$work_dir/input.json"
PATH="$work_dir/empty-bin" "$BASH" "$plugin_root/hooks/run_r_hook.sh" \
  hooks/guard_generated_files.R < "$work_dir/input.json" \
  > "$work_dir/stdout" 2> "$work_dir/stderr"
status=$?
stdout_text="$(cat "$work_dir/stdout")"
stderr_text="$(cat "$work_dir/stderr")"
if [ "$status" -eq 0 ] && [ -z "$stdout_text" ] && [ -z "$stderr_text" ]; then
  pass "Without Rscript on PATH the R hooks do nothing"
else
  fail "Without Rscript on PATH the R hooks do nothing"
fi

# 8. Summary ####
printf '\n%d passed, %d failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
