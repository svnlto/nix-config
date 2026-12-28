#!/usr/bin/env bash
# System packages for a devbox on an existing Ubuntu host, run as root by
# `just devbox-up-remote` before bootstrap-root.sh. The Containerfile does this
# for the container machine; keep the two package lists in step.
set -euo pipefail

packages=(ca-certificates locales zsh git curl xz-utils)
# Leave an existing Docker install (e.g. docker-ce) alone; docker.io conflicts with it.
command -v docker >/dev/null || packages+=(docker.io)

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${packages[@]}"
locale-gen en_GB.UTF-8
