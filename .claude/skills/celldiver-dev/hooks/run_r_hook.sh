#!/usr/bin/env bash
# Runs one of this plugin's R hook scripts:
#
#   run_r_hook.sh <script, relative to the plugin root> [arguments...]
#
# - Without Rscript on PATH the hook does nothing (exit 0), so machines
#   without R never see hook errors.
# - Starting R takes about 0.2 s. For the two edit hooks, a quick text check
#   skips R when the edit cannot matter: the guard only cares about
#   NAMESPACE and .Rd files, the syntax check only about .R files.
# - R starts with --no-init-file, so output from an .Rprofile cannot corrupt
#   the JSON that Claude Code reads from a hook's stdout.

script="$1"
shift

command -v Rscript >/dev/null 2>&1 || exit 0

input="$(cat)"

case "$script" in
  hooks/guard_generated_files.R)
    pattern='NAMESPACE|[.]Rd"'
    ;;
  hooks/check_edited_file.R)
    pattern='"file_path"[[:space:]]*:[[:space:]]*"[^"]*[.][Rr]"'
    ;;
  *)
    pattern=''
    ;;
esac
if [ -n "$pattern" ] && ! printf '%s' "$input" | grep -Eq -- "$pattern"; then
  exit 0
fi

plugin_root="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
printf '%s' "$input" | Rscript --no-init-file "$plugin_root/$script" "$@"
