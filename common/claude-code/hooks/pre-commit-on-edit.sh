#!/usr/bin/env bash
# PostToolUse(Edit|Write) — runs the repo's pre-commit hooks on the edited file
# and feeds failures back (exit 2). Only where `pre-commit install` was run:
# a repo's hooks are its own code, so an untrusted clone must not run them.

set -u

f=$(jq -r '.tool_input.file_path // empty')
[ -n "$f" ] || exit 0
root=$(git -C "$(dirname "$f")" rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$root" || exit 0
[ -f .pre-commit-config.yaml ] || exit 0
grep -qs pre-commit "$(git rev-parse --git-path hooks/pre-commit)" || exit 0

# terraform-lock downloads every provider for several platforms into /tmp; too heavy per edit
skip=flake-check,terraform-lock

if command -v direnv >/dev/null && direnv exec "$root" true >/dev/null 2>&1; then
  out=$(SKIP=$skip direnv exec "$root" pre-commit run --files "$f" 2>&1)
else
  out=$(SKIP=$skip pre-commit run --files "$f" 2>&1)
fi && exit 0

printf '%s\n' "$out" >&2
exit 2
