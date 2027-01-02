#!/usr/bin/env bash
# System packages and host settings for a devbox on an existing Ubuntu host,
# run as root by `just devbox-up-remote` and `just devbox-host` before
# bootstrap-root.sh. Usage: bootstrap-host.sh [time-zone]
set -euo pipefail

[ -z "${1:-}" ] || timedatectl set-timezone "$1"

packages=(ca-certificates locales zsh git curl xz-utils glances)
# A virtual display for signing in to a GUI-only client on a box with no screen.
packages+=(xvfb x11vnc openbox)
# Leave an existing Docker install (e.g. docker-ce) alone; docker.io conflicts with it.
command -v docker >/dev/null || packages+=(docker.io)

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${packages[@]}"
locale-gen en_GB.UTF-8

# Tailscale is not in Ubuntu's archive; its own repo is fetched with the curl installed above.
codename=$(sed -n 's/^VERSION_CODENAME=//p' /etc/os-release)
tailscale_repo="https://pkgs.tailscale.com/stable/ubuntu/$codename"
curl -fsSL "$tailscale_repo.noarmor.gpg" -o /usr/share/keyrings/tailscale-archive-keyring.gpg
curl -fsSL "$tailscale_repo.tailscale-keyring.list" -o /etc/apt/sources.list.d/tailscale.list
apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y tailscale

cat >/etc/sysctl.d/90-devbox.conf <<'EOF'
fs.inotify.max_user_watches = 524288
fs.inotify.max_user_instances = 1024
kernel.panic = 10
kernel.panic_on_oops = 1
# Ubuntu's AppArmor blocks the user namespaces that the Playwright and Electron sandboxes need.
kernel.apparmor_restrict_unprivileged_userns = 0
EOF
sysctl -q -p /etc/sysctl.d/90-devbox.conf

printf '* soft nofile 65536\n* hard nofile 1048576\n' >/etc/security/limits.d/90-devbox.conf
# Rex and other user services take their limit from the user manager, not from PAM.
install -d /etc/systemd/user.conf.d
printf '[Manager]\nDefaultLimitNOFILE=65536:1048576\n' >/etc/systemd/user.conf.d/90-devbox.conf

# Ubuntu 26.04 keeps /tmp in RAM, which builds fill; it is on disk from the next boot.
systemctl mask tmp.mount

# Passwords go off only once a key can log in, so a first setup by password is not locked out.
if [ -s "$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)/.ssh/authorized_keys" ]; then
  # sshd keeps the first value it reads, so this must sort before 50-cloud-init.conf.
  printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\n' >/etc/ssh/sshd_config.d/00-devbox.conf
  sshd -t
  systemctl reload ssh
else
  echo "skip: ssh passwords stay on (no authorized_keys yet); run \`just devbox-host\` after setup"
fi

# Ignored where there is no battery.
echo 'w- /sys/class/power_supply/BAT*/charge_control_end_threshold - - - - 80' >/etc/tmpfiles.d/90-devbox-battery.conf
systemd-tmpfiles --create /etc/tmpfiles.d/90-devbox-battery.conf

# Google's package is amd64 only, and adds its own apt source for updates.
if [ "$(dpkg --print-architecture)" = amd64 ]; then
  if ! command -v google-chrome-stable >/dev/null; then
    deb=$(mktemp --suffix=.deb)
    curl -fsSL https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb -o "$deb"
    # apt reads the file as its own sandbox user.
    chmod 644 "$deb"
    DEBIAN_FRONTEND=noninteractive apt-get install -y "$deb"
    rm -f "$deb"
  fi
  # unattended-upgrades covers only Ubuntu's own sources by default.
  echo 'Unattended-Upgrade::Origins-Pattern:: "site=dl.google.com";' >/etc/apt/apt.conf.d/53devbox-apps
fi
