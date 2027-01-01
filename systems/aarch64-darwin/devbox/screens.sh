#!/usr/bin/env bash
# Adds the t3os agent screens (a private VNC screen per agent session, the
# desktop MCP server) to devbox with t3os-adopt, a third-party tool, at a
# reviewed commit. Piped in by `just devbox-screens`; needs passwordless sudo.
# Usage: screens.sh [plan|apply|check|undo]
set -euo pipefail

action=${1:-apply}
repo=https://github.com/Aryan-Poonacha/t3os-adopt
rev=2fb1dd59b347ce6d16edb2cb66b8998479d66314
dir="$HOME/.local/share/t3os-adopt"
notes="$HOME/.config/t3os/notes.md"

[ -d "$dir/.git" ] || git clone -q "$repo" "$dir"
git -C "$dir" fetch -q origin "$rev"
git -C "$dir" checkout -q --detach "$rev"

options=()
case $action in
  plan | apply)
    mkdir -p "$(dirname "$notes")"
    cat >"$notes" <<'NOTES'
- Tools on this box come from Nix (home-manager), and the shell is zsh. For a missing tool, prefer `nix shell --inputs-from ~/.config/nix nixpkgs#<tool>` over apt.
- To show your screen to your user, run `rex open vnc://localhost:<port>` in a Rex terminal, with the port from `screen_info`. Rex forwards the port and opens a viewer on their computer. The main screen is port 5999.
NOTES
    # Nix provides the tools, and the updates part would also restart Tailscale, the only way in.
    options=(--without tools --without updates --repos "$HOME/src" --notes "$notes")
    ;;
esac

# stdin is this script: the tool must not read it.
"$dir/t3os-adopt" "$action" "${options[@]}" </dev/null
