#!/usr/bin/env bash
# Applies <ref> of this flake's devbox profile (devbox-x86 on x86) inside the
# box: clone or fast-forward ~/.config/nix, build, activate. Then installs
# Claude Code, or updates it to the newest release. Piped in by
# `just devbox-up-remote` (first install) and `just devbox-update`.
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
  # Home-manager links files such as Claude's settings.json live from this checkout, so a merge must never leave conflict markers in it.
  if ! git -C "$flake_dir" diff --quiet HEAD; then
    echo "$flake_dir has uncommitted changes; commit, stash or restore them, then rerun:" >&2
    git -C "$flake_dir" status --short --untracked-files=no >&2
    exit 1
  fi
  run git -C "$flake_dir" fetch origin "$ref"
  run git -C "$flake_dir" checkout "$ref"
  run git -C "$flake_dir" merge --ff-only FETCH_HEAD
else
  run git clone --branch "$ref" "$flake_url" "$flake_dir"
fi

# The flake's own pinned home-manager; existing dotfiles from /etc/skel are
# moved aside rather than blocking activation.
run nix --extra-experimental-features 'nix-command flakes' build \
  "$flake_dir#homeConfigurations.$profile.activationPackage" -o "$HOME/.cache/devbox-hm"
run env HOME_MANAGER_BACKUP_EXT=pre-devbox "$HOME/.cache/devbox-hm/activate"

# Anthropic's installer, not a Nix package: the version is not tied to the pinned nixpkgs.
if [ -x "$HOME/.local/bin/claude" ]; then
  run "$HOME/.local/bin/claude" update
else
  run bash -c 'curl -fsSL https://claude.ai/install.sh | bash'
fi
