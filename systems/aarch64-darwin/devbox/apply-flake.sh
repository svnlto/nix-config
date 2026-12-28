#!/usr/bin/env bash
# Applies <ref> of this flake's devbox profile (devbox-x86 on x86) inside the
# box: clone or fast-forward ~/.config/nix, build, activate. Piped in by
# `just devbox-up` / `devbox-up-remote` (first install) and `just devbox-update`.
# Usage: apply-flake.sh <flake-url> <ref>
# DEVBOX_DRY_RUN=1 prints network/build steps instead of running them.
set -euo pipefail

flake_url=${1:?usage: apply-flake.sh <flake-url> <ref>}
ref=${2:?usage: apply-flake.sh <flake-url> <ref>}
flake_dir="$HOME/.config/nix"
case "$(uname -m)" in
  x86_64) profile=devbox-x86 ;;
  *) profile=devbox ;;
esac

run() {
  if [ -n "${DEVBOX_DRY_RUN:-}" ]; then echo "would: $*"; else "$@"; fi
}

if [ -d "$flake_dir/.git" ]; then
  run git -C "$flake_dir" fetch origin "$ref"
  run git -C "$flake_dir" checkout "$ref"
  run git -C "$flake_dir" merge --ff-only --autostash FETCH_HEAD
else
  run git clone --branch "$ref" "$flake_url" "$flake_dir"
fi

# The flake's own pinned home-manager; existing dotfiles from /etc/skel are
# moved aside rather than blocking activation.
run nix --extra-experimental-features 'nix-command flakes' build \
  "$flake_dir#homeConfigurations.$profile.activationPackage" -o "$HOME/.cache/devbox-hm"
# `container machine run` sets no USER, which activate requires.
run env USER="$(id -un)" HOME_MANAGER_BACKUP_EXT=pre-devbox "$HOME/.cache/devbox-hm/activate"
