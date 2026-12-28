#!/usr/bin/env bash
# System packages for a devbox on an existing Ubuntu host, run as root by
# `just devbox-up-remote` before bootstrap-root.sh.
set -euo pipefail

packages=(ca-certificates locales zsh git curl xz-utils glances)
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
