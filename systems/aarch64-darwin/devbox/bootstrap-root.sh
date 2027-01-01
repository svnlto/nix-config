#!/usr/bin/env bash
# Per-host root setup for devbox, run by `just devbox-up-remote` and
# `just devbox-host` via sudo after bootstrap-host.sh.
# Usage: bootstrap-root.sh <user>
set -euo pipefail

user=${1:?usage: bootstrap-root.sh <user>}
nix_installer="https://releases.nixos.org/nix/nix-2.36.0/install"
nix_installer_sha="8388dfd4d3c3a0c2dc79f764d453eafcc244255f47c93c1958f4775af22f0353"

usermod -aG docker "$user"
chsh -s /usr/bin/zsh "$user"
# A user manager without a login, so home-manager timers (nix.gc) run.
loginctl enable-linger "$user"

# Agents on the box cannot answer a password prompt. Checked first: a bad file here breaks sudo.
sudoers=$(mktemp)
echo "$user ALL=(ALL) NOPASSWD:ALL" >"$sudoers"
visudo -cqf "$sudoers"
install -m 440 "$sudoers" /etc/sudoers.d/90-devbox
rm -f "$sudoers"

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
