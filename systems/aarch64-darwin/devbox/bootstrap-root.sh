#!/usr/bin/env bash
# Per-box root setup for devbox, run by `just devbox-up` via
# `container machine run --root` or by `just devbox-up-remote` via sudo.
# Usage: bootstrap-root.sh <user>
# System packages live in the Containerfile / bootstrap-host.sh; this does what must differ
# per box (host keys) or needs the running system (user groups, Nix daemon).
set -euo pipefail

user=${1:?usage: bootstrap-root.sh <user>}
nix_installer="https://releases.nixos.org/nix/nix-2.36.0/install"
nix_installer_sha="8388dfd4d3c3a0c2dc79f764d453eafcc244255f47c93c1958f4775af22f0353"

# Runs right after `container machine create`; logind (D-Bus) isn't up yet.
systemctl is-system-running --wait >/dev/null || true
ssh-keygen -A
# Only the container image ships this; a real host's sshd unit owns /run/sshd.
if [ -f /usr/lib/tmpfiles.d/devbox-sshd.conf ]; then
  systemd-tmpfiles --create /usr/lib/tmpfiles.d/devbox-sshd.conf
fi
usermod -aG docker "$user"
chsh -s /usr/bin/zsh "$user"
# A user manager without a login, so home-manager timers (nix.gc) run.
loginctl enable-linger "$user"

if [ ! -d /nix ]; then
  tmp=$(mktemp)
  curl -fsSL "$nix_installer" -o "$tmp"
  echo "$nix_installer_sha  $tmp" | sha256sum -c --quiet
  sh "$tmp" --daemon --yes </dev/null
  rm -f "$tmp"
fi

# Lets the profile's nix.settings apply instead of warning on every nix command.
if ! grep -q '^trusted-users' /etc/nix/nix.conf; then
  echo "trusted-users = root $user" >>/etc/nix/nix.conf
  systemctl restart nix-daemon
fi
