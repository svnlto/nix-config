#!/usr/bin/env bash
# Per-box user setup for devbox, piped in by `just devbox-up` via
# `container machine run`. apply-flake.sh then applies the config.
# Reads staged files from $DEVBOX_IN (default /tmp/devbox-in): operator.pub
# (required), ssh_config.local, gitconfig-local, repos, known_hosts (optional).
set -euo pipefail

in=${DEVBOX_IN:-/tmp/devbox-in}

# Copies a staged file into place, or notes that it was not provided.
install_optional() {
  local name=$1 dest=$2 mode=$3
  if [ -f "$in/$name" ]; then
    install -D -m "$mode" "$in/$name" "$dest"
  else
    echo "skip: $name (not staged)"
  fi
}

[ -f "$in/operator.pub" ] || { echo "missing $in/operator.pub" >&2; exit 1; }
install -d -m 700 "$HOME/.ssh"
touch "$HOME/.ssh/authorized_keys"
chmod 600 "$HOME/.ssh/authorized_keys"
grep -qxF -f "$in/operator.pub" "$HOME/.ssh/authorized_keys" \
  || cat "$in/operator.pub" >>"$HOME/.ssh/authorized_keys"

install_optional ssh_config.local "$HOME/.ssh/config.local" 600
install_optional gitconfig-local "$HOME/.gitconfig-local" 644
install_optional repos "$HOME/.config/devbox/repos" 644
install_optional known_hosts "$HOME/.ssh/known_hosts" 600
