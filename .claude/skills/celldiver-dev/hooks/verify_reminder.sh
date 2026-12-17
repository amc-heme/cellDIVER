#!/usr/bin/env bash
# Stop hook: when R files edited in this clone have not passed
# /celldiver-dev:verify, show the user a one-line note. It never blocks
# Claude and always exits 0.
#
# check_edited_file.R lists each edited R file in
# <git dir>/celldiver-dev/unverified, and verify.R deletes that list after a
# clean run. Files with no uncommitted changes left (committed or reverted)
# are dropped here. Pure bash and git, so ending a turn stays fast.

project_dir="${CLAUDE_PROJECT_DIR:-$PWD}"
git_dir="$(git -C "$project_dir" rev-parse --absolute-git-dir 2>/dev/null)" || exit 0
list_file="$git_dir/celldiver-dev/unverified"
[ -s "$list_file" ] || exit 0

pending=()
while IFS= read -r path || [ -n "$path" ]; do
  [ -n "$path" ] || continue
  if [ -n "$(git -C "$project_dir" status --porcelain -- "$path" 2>/dev/null)" ]; then
    pending+=("$path")
  fi
done < "$list_file"

if [ "${#pending[@]}" -eq 0 ]; then
  rm -f "$list_file"
  exit 0
fi
printf '%s\n' "${pending[@]}" > "$list_file"

count="${#pending[@]}"
shown=""
index=0
for path in "${pending[@]}"; do
  index=$((index + 1))
  [ "$index" -le 5 ] && shown="${shown:+$shown, }$path"
done
[ "$count" -gt 5 ] && shown="$shown and $((count - 5)) more"
if [ "$count" -eq 1 ]; then
  subject="1 edited R file has"
else
  subject="$count edited R files have"
fi
message="celldiver-dev: $subject not passed /celldiver-dev:verify (lint + tests) yet: $shown"

# Escape for a JSON string: backslashes, double quotes and tabs.
message="${message//\\/\\\\}"
message="${message//\"/\\\"}"
message="${message//	/\\t}"
printf '{"systemMessage": "%s"}\n' "$message"
exit 0
