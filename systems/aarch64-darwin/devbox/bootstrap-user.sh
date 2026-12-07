#!/usr/bin/env bash
# Per-box user setup for devbox, piped in by `just devbox-up` via
# `container machine run`. Usage: bootstrap-user.sh <flake-url> <ref>
# Reads staged files from $DEVBOX_IN (default /tmp/devbox-in): operator.pub
# (required), ssh_config.local, gitconfig-local, repos, known_hosts (optional).
# DEVBOX_DRY_RUN=1 prints network/build steps instead of running them.
set -euo pipefail

flake_url=${1:?usage: bootstrap-user.sh <flake-url> <ref>}
ref=${2:?usage: bootstrap-user.sh <flake-url> <ref>}
in=${DEVBOX_IN:-/tmp/devbox-in}
flake_dir="$HOME/.config/nix"

run() {
  if [ -n "${DEVBOX_DRY_RUN:-}" ]; then echo "would: $*"; else "$@"; fi
}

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

if [ -d "$flake_dir/.git" ]; then
  run git -C "$flake_dir" fetch origin "$ref"
  run git -C "$flake_dir" checkout "$ref"
  run git -C "$flake_dir" merge --ff-only FETCH_HEAD
else
  run git clone --branch "$ref" "$flake_url" "$flake_dir"
fi

# The flake's own pinned home-manager; existing dotfiles from /etc/skel are
# moved aside rather than blocking activation.
run nix --extra-experimental-features 'nix-command flakes' build \
  "$flake_dir#homeConfigurations.devbox.activationPackage" -o "$HOME/.cache/devbox-hm"
# `container machine run` sets no USER, which activate requires.
run env USER="$(id -un)" HOME_MANAGER_BACKUP_EXT=pre-devbox "$HOME/.cache/devbox-hm/activate"
