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

# Validate the flake without building
check:
    {{ nix }} flake check --no-build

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
# Untracked inputs: ~/.config/devbox/{repos,ssh_config.local}, ~/.gitconfig-local,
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
      echo "devbox exists; use: just devbox-rebuild {{ ref }}" >&2; exit 1
    fi
    just _devbox-preflight "{{ ref }}"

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
    stage "$cfg/repos" repos
    stage "$cfg/ssh_config.local" ssh_config.local
    stage "$HOME/.gitconfig-local" gitconfig-local
    stage "$HOME/.ssh/known_hosts" known_hosts
    in_box -- bash -l -s "$flake_url" "{{ ref }}" <"$dir/bootstrap-user.sh"

    printf 'devbox %s\n' "$(echo 'cut -d" " -f1,2 /etc/ssh/ssh_host_ed25519_key.pub' | in_box --root -- bash -s)" >"$cfg/known_hosts"
    ssh devbox true
    clone_rc=0
    ssh devbox 'bash -s' <"$dir/clone-projects.sh" || clone_rc=$?

    echo "devbox ready. Next: herdr machine add devbox; then in the box: glab auth login, claude"
    [ "$clone_rc" -eq 0 ] || echo "some project clones failed (listed above)" >&2
    exit "$clone_rc"

# Delete devbox (unpushed work, images and volumes are lost) and build it again
devbox-rebuild ref="main":
    #!/usr/bin/env bash
    set -euo pipefail
    just _devbox-preflight "{{ ref }}"
    read -r -p 'Type "devbox" to delete it (unpushed work, images and volumes are lost): ' answer
    [ "$answer" = devbox ] || { echo "not confirmed; nothing deleted" >&2; exit 1; }
    container machine stop devbox >/dev/null 2>&1 || true
    container machine delete devbox
    just devbox-up "{{ ref }}"

# Checks a failed build should not get past: <ref> is on origin, the image builds
_devbox-preflight ref:
    #!/usr/bin/env bash
    set -euo pipefail
    dir=systems/aarch64-darwin/devbox
    flake_url=$(git remote get-url origin | sed -E 's#^git@github\.com:#https://github.com/#')
    git ls-remote --exit-code "$flake_url" "{{ ref }}" >/dev/null \
      || { echo "ref {{ ref }} not on origin; push it first" >&2; exit 1; }
    container build --progress plain -t devbox-base:latest -f "$dir/Containerfile" "$dir" </dev/null
