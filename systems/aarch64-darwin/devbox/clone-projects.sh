#!/usr/bin/env bash
# Clones the devbox project list, run over `ssh devbox` so git uses the agent
# forwarded from rick. List: ~/.config/devbox/repos, one `<work|private> <url>`
# per line, `#` comments allowed. Targets: ~/projects/<group>/<repo>.
# Existing targets are skipped; failures are listed and make the exit non-zero.
# DEVBOX_DRY_RUN=1 prints the clones instead of running them.
set -uo pipefail

list="$HOME/.config/devbox/repos"
[ -f "$list" ] || { echo "no repo list at $list; nothing to clone"; exit 0; }

failed=()
while read -r group url _; do
  case "$group" in
    '' | '#'*) continue ;;
    work | private) ;;
    *) echo "bad group '$group' for $url (want work or private)" >&2; failed+=("$url"); continue ;;
  esac
  name=${url%/}
  name=${name##*/}
  name=${name##*:}
  name=${name%.git}
  target="$HOME/projects/$group/$name"
  if [ -e "$target" ]; then
    echo "skip: $target (exists)"
  elif [ -n "${DEVBOX_DRY_RUN:-}" ]; then
    echo "would: git clone $url $target"
  else
    mkdir -p "$HOME/projects/$group"
    git clone "$url" "$target" || failed+=("$url")
  fi
done <"$list"

if [ ${#failed[@]} -gt 0 ]; then
  printf 'failed: %s\n' "${failed[@]}" >&2
  exit 1
fi
