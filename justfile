# Nix config task runner. Recipes run from the repo root.
# `just` with no args lists everything. Tools come from `nix develop`.

set shell := ["bash", "-euc"]

# `just`'s non-interactive bash doesn't inherit the user's nix.conf experimental
# features, so invoke nix with them explicit (mirrors the pre-commit flake-check).
nix := "nix --extra-experimental-features 'nix-command flakes'"

# List available recipes
default:
    @just --list

# --- build / apply ---------------------------------------------------------

# Apply the config for this host (macOS darwin-rebuild, Linux home-manager)
switch:
    #!/usr/bin/env bash
    set -euo pipefail
    case "$(uname -s)" in
      Darwin)
        sudo /run/current-system/sw/bin/darwin-rebuild switch \
          --flake .#"$(scutil --get LocalHostName)" ;;
      Linux)
        case "$(uname -m)" in
          x86_64)        home-manager switch --flake .#"${HM_FLAKE_PROFILE:-minimal-x86}" ;;
          aarch64|arm64) home-manager switch --flake .#"${HM_FLAKE_PROFILE:-minimal-arm}" ;;
          *) echo "unsupported arch: $(uname -m)" >&2; exit 1 ;;
        esac ;;
      *) echo "unsupported OS: $(uname -s)" >&2; exit 1 ;;
    esac

# Evaluate every host, macOS and Linux, without building
check:
    {{ nix }} flake check --no-build --all-systems

# Update all flake inputs
update:
    {{ nix }} flake update

# Advance only the hand-picked fresh-tools channel
update-fresh:
    {{ nix }} flake update nixpkgs-unstable

# Update every input then apply
upgrade: update switch

# --- quality ---------------------------------------------------------------

# Format all Nix files (RFC style)
fmt:
    nixfmt $(git ls-files '*.nix')

# Run every pre-commit hook against all files
pre-commit:
    pre-commit run --all-files

# --- claude skill/agent evals ---------------------------------------------

# Tier 1: static frontmatter lint (deterministic, no model calls)
lint-skills:
    python3 common/claude-code/eval/lint-skills.py

# Tier 2: routing eval (makes `claude` model calls; on demand). e.g. `just route-eval -v`
route-eval *ARGS:
    common/claude-code/eval/routing/run.sh {{ ARGS }}

# Tier 3: functional eval (headless runs with tool use; on demand). e.g. `just func-eval bugfix`
func-eval *ARGS:
    common/claude-code/eval/functional/run.sh {{ ARGS }}

# Run every deterministic eval (currently Tier 1)
eval: lint-skills

# --- housekeeping ----------------------------------------------------------

# Garbage-collect store generations older than 7 days
clean:
    nix-collect-garbage --delete-older-than 7d

# Deep clean: collect all + optimise the store
clean-deep:
    nix-collect-garbage -d && {{ nix }} store optimise

# --- morty (Zscaler VM) ----------------------------------------------------

# Build the morty-work golden image via Packer (plain Zscaler appliance, no nix).
# <operator_pub> is the SSH public key authorized on the VM. Pass force=1 to
# rebuild over an existing image.
build-work-vm operator_pub force="":
    #!/usr/bin/env bash
    set -euo pipefail
    command -v packer >/dev/null || { echo "packer missing (nixswitch to install)" >&2; exit 1; }
    [ -f "{{ operator_pub }}" ] || { echo "operator pubkey {{ operator_pub }} not found" >&2; exit 1; }
    if tart list --format json | jq -e '.[]|select(.Name=="morty-work")' >/dev/null; then
      [ -n "{{ force }}" ] || { echo "morty-work exists; pass force=1 to rebuild" >&2; exit 1; }
      tart delete morty-work
    fi
    packer init systems/aarch64-darwin/vm/morty.pkr.hcl
    packer build -var "operator_pub={{ operator_pub }}" systems/aarch64-darwin/vm/morty.pkr.hcl
    # New golden image, new host keys: drop the old pin so the tunnel re-pins.
    rm -f "$HOME/.config/corp/morty_known_hosts"

# CoW-clone the daily VM from the golden image. Never clone morty after sign-in.
spawn-morty:
    #!/usr/bin/env bash
    set -euo pipefail
    tart list --format json | jq -e '.[]|select(.Name=="morty-work")' >/dev/null \
      || { echo "no golden image; run build-work-vm" >&2; exit 1; }
    tart list --format json | jq -e '.[]|select(.Name=="morty")' >/dev/null \
      && { echo "morty exists; delete it first to re-clone" >&2; exit 1; } || true
    tart clone morty-work morty
    # The base image's serial is shared by all its users; Zscaler keys devices on it.
    tart set morty --random-serial
    echo "spawned morty. Run: tart run morty"

# --- devbox (personal dev machine) -----------------------------------------
# An Apple container machine built from this flake; not Jetify's `devbox` CLI.
# Untracked inputs: ~/.config/devbox/ssh_config.local, ~/.gitconfig-local,
# ~/.ssh/known_hosts.

# Create the devbox machine from <ref> (must be pushed: the box clones origin)
devbox-up ref="main":
    #!/usr/bin/env bash
    set -euo pipefail
    dir=systems/aarch64-darwin/devbox
    cfg="$HOME/.config/devbox"
    key="$HOME/.ssh/devbox_operator"
    flake_url=$(git remote get-url origin | sed -E 's#^git@github\.com:#https://github.com/#')
    # Every in-box script goes over stdin: `container machine run` re-splits quoted args.
    in_box() { container machine run -i -n devbox "$@"; }

    if container machine inspect devbox >/dev/null 2>&1; then
      echo "devbox exists; apply config changes with: just devbox-update {{ ref }}" >&2; exit 1
    fi
    just _devbox-ref-pushed "{{ ref }}"
    container build --progress plain -t devbox-base:latest -f "$dir/Containerfile" "$dir" </dev/null

    [ -f "$key" ] || ssh-keygen -q -t ed25519 -N '' -C devbox-operator -f "$key"
    mkdir -p "$cfg"

    container machine create devbox-base:latest --name devbox --home-mount none --cpus 4 --memory 8G
    in_box --root -- bash -s "$(id -un)" <"$dir/bootstrap-root.sh"

    stage() { # <src> <name>: copy a rick file into the box's staging dir
      if [ -f "$1" ]; then
        printf 'mkdir -p /tmp/devbox-in && base64 -d >/tmp/devbox-in/%s <<"EOF"\n%s\nEOF\n' "$2" "$(base64 <"$1")" | in_box -- bash -s
      fi
    }
    stage "$key.pub" operator.pub
    stage "$cfg/ssh_config.local" ssh_config.local
    stage "$HOME/.gitconfig-local" gitconfig-local
    stage "$HOME/.ssh/known_hosts" known_hosts
    in_box -- bash -s <"$dir/bootstrap-user.sh"
    in_box -- bash -l -s "$flake_url" "{{ ref }}" <"$dir/apply-flake.sh"

    printf 'devbox %s\n' "$(echo 'cut -d" " -f1,2 /etc/ssh/ssh_host_ed25519_key.pub' | in_box --root -- bash -s)" >"$cfg/known_hosts"
    ssh devbox true

    echo "devbox ready. Next: herdr machine add devbox; then in the box: glab auth login, claude"

# Set up devbox on an existing Ubuntu host you can already ssh into as a sudoer
devbox-up-remote host ref="main":
    #!/usr/bin/env bash
    set -euo pipefail
    dir=systems/aarch64-darwin/devbox
    key="$HOME/.ssh/devbox_operator"
    user=$(id -un)
    flake_url=$(git remote get-url origin | sed -E 's#^git@github\.com:#https://github.com/#')

    just _devbox-ref-pushed "{{ ref }}"
    remote_user=$(ssh "{{ host }}" id -un)
    [ "$remote_user" = "$user" ] \
      || { echo "{{ host }} logs in as $remote_user; the profile is built for $user" >&2; exit 1; }
    [ -f "$key" ] || ssh-keygen -q -t ed25519 -N '' -C devbox-operator -f "$key"

    tmp=$(ssh "{{ host }}" mktemp -d)
    ssh "{{ host }}" mkdir "$tmp/in"
    scp -q "$dir/bootstrap-host.sh" "$dir/bootstrap-root.sh" "{{ host }}:$tmp/"
    stage() { # <src> <name>: copy a rick file into the host's staging dir
      if [ -f "$1" ]; then scp -q "$1" "{{ host }}:$tmp/in/$2"; fi
    }
    stage "$key.pub" operator.pub
    stage "$HOME/.config/devbox/ssh_config.local" ssh_config.local
    stage "$HOME/.gitconfig-local" gitconfig-local
    stage "$HOME/.ssh/known_hosts" known_hosts

    # Run from files, not stdin: sudo needs the tty for its password prompt.
    ssh -t "{{ host }}" "sudo bash $tmp/bootstrap-host.sh && sudo bash $tmp/bootstrap-root.sh $user"
    ssh "{{ host }}" DEVBOX_IN="$tmp/in" bash -s <"$dir/bootstrap-user.sh"
    ssh "{{ host }}" bash -l -s "$flake_url" "{{ ref }}" <"$dir/apply-flake.sh"
    ssh "{{ host }}" rm -r "$tmp"

    echo "devbox ready on {{ host }}. Give its Host entry in ~/.ssh/config.local:"
    echo "  IdentityFile ~/.ssh/devbox_operator, IdentitiesOnly yes, ForwardAgent yes"

# Apply pushed <ref> of this flake inside devbox (or <host>); projects, logins and images stay
devbox-update ref="main" host="devbox":
    #!/usr/bin/env bash
    set -euo pipefail
    flake_url=$(git remote get-url origin | sed -E 's#^git@github\.com:#https://github.com/#')
    just _devbox-ref-pushed "{{ ref }}"
    ssh "{{ host }}" bash -l -s "$flake_url" "{{ ref }}" <systems/aarch64-darwin/devbox/apply-flake.sh

# Boot devbox; `ssh devbox` refuses to start a stopped box on its own
devbox-start:
    container machine run -n devbox -- true

# Stop devbox; it stays stopped until `just devbox-start`
devbox-stop:
    container machine stop devbox

_devbox-ref-pushed ref:
    #!/usr/bin/env bash
    set -euo pipefail
    flake_url=$(git remote get-url origin | sed -E 's#^git@github\.com:#https://github.com/#')
    git ls-remote --exit-code "$flake_url" "{{ ref }}" >/dev/null \
      || { echo "ref {{ ref }} not on origin; push it first" >&2; exit 1; }
