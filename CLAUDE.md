# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when
working with code in this repository.

## Core Commands

The `justfile` is the canonical command surface — run recipes from the
repo root (`just` lists them). Tools come from `nix develop` (direnv
loads it automatically).

`just` runs recipes in a non-interactive bash that does not inherit the
user's `nix.conf`, so its recipes invoke nix with
`--extra-experimental-features 'nix-command flakes'` explicitly. Keep
that when adding nix-invoking recipes.

Equivalent shell aliases exist for the apply path — `nixswitch` (macOS
alias, resolves the hostname via `scutil`; Linux shell function,
arch-detecting). Add `--show-trace` to debug builds.

`nix flake check` does not evaluate `darwinConfigurations` or
`homeConfigurations` on its own; the `checks` output in `flake.nix`
exposes every host so the pre-commit `flake-check` (`--all-systems`)
evaluates them. Add new hosts there.

## Commit Convention

This repo follows [Conventional Commits](https://www.conventionalcommits.org/).

Format: `<type>(<scope>): <subject>`

Types: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `chore`, `revert`
Scopes: `darwin`, `common`, `deps`, `release`

## Architecture Overview

Cross-platform Nix configuration managing macOS hosts (nix-darwin)
and Linux dev environments (home-manager). No NixOS support.

### Hosts

Defined in `flake.nix`:

- `rick` — personal macOS (user `svenlito`, personal Homebrew)
- `schwifty` — music studio macOS (user `svenlito`, `homebrew/schwifty.nix`)
- Work macOS — not yet wired. Add a `mkDarwinSystem` entry once the
  machine identifier is known, pulling `homebrew/work.nix` +
  `systems/aarch64-darwin/corporate.nix` (a vendor-agnostic managed-Mac
  skeleton — fill in the employer's VPN CA / SSO / tooling there)
- `minimal-x86` / `minimal-arm` — Linux home-manager (containers, cloud)
- `devbox` / `devbox-x86` — Linux home-manager profile for rick's
  personal dev machine, an existing Ubuntu host (`devbox-x86` on x86).
  `just devbox-up-remote <host> <ref>` sets a host up over ssh (sudo on
  the host), including Tailscale and a Rex server;
  `just devbox-update <ref> [host]` applies config changes in place
  (projects, logins and images stay) and updates Claude Code, which comes
  from Anthropic's installer there, not from Nix. Both pull the flake from
  origin, so push the ref first. `just devbox-host [host]` re-applies only the
  root-level setup (apt packages, kernel, ssh and sudo settings) from the
  local checkout. `just devbox-screens [action] [host]` runs the pinned
  third-party t3os-adopt for the agent screens (VNC, desktop MCP); its
  files live outside Nix, under `/etc` and `/usr/local` on the host.
  Bootstrap scripts live in `systems/aarch64-darwin/devbox/`; the profile
  sets `HM_FLAKE_PROFILE` so `nixswitch` on the host applies it. The
  current host is on the
  tailnet as `devbox`; rick's `ssh devbox` entry (`vm-host.nix`) reaches
  it through `tailscale nc`. Any other host's ssh `Host` entry is
  untracked, in `~/.ssh/config.local`

Every macOS host shares `homebrew/common.nix` (baseline) + its own
`homebrew/<host>.nix` (host-specific brews/casks).

macOS builds via `mkDarwinSystem`, Linux via `mkHomeManagerConfig`.
Both validate the username and apply the fresh-tools overlay.

### Fresh-tools overlay

`nixpkgs` is pinned to stable (`nixos-26.05`). Hand-picked tools that
need to be newer come from a separately-pinned `nixpkgs-unstable` input
via `common/overlays/fresh-tools.nix` (`freshToolsOverlay`). Advance the
stable base and the fresh channel independently (`nix flake update` vs
`nix flake update nixpkgs-unstable`). The overlay is applied in
`mkNixpkgs` AND re-applied inside `mkDarwinSystem` (nix-darwin builds its
own pkgs) — add it in both places if you change how pkgs is constructed.

The current list is `freshTools` in that file.

### Terminal

Rex is the terminal: `rex-app` cask in `homebrew/personal.nix`, config in
`common/rex/`. Its light/dark themes are set in the app, not in Nix.

"Glance at…" in Rex's palette on the Macs shows devbox's main agent screen
in a pane. It is the third-party rex-glance, pinned as a flake input and
built in the fresh-tools overlay with the `common/rex/glance-*.patch` files;
the devbox profile's `glance-screen` user service serves the screen to it.

## Package Management

- **Shared packages**: `common/packages.nix` — `corePackages` on every
  host; `devPackages` (toolchains, infra CLIs) and the JDK on Linux
  profiles only, since development happens in `devbox`, not on the Macs
- **macOS-only**: `common/packages.nix` (`darwinSystemPackages`) —
  imported via `systems/aarch64-darwin/default.nix`
- **macOS GUI apps**: `systems/aarch64-darwin/homebrew/`

**Never** put macOS-only packages (like `reattach-to-user-namespace`)
in shared lists — they break Linux builds.

## Claude Code Integration

Conventions for `common/claude-code/` (settings, skills, evals) live in
`.claude/rules/claude-code.md`, which loads when working under that
directory.

## Pre-commit Hooks

markdownlint excludes `common/claude-code/agents/` — machine-consumed
content that intentionally leads with prose instead of an H1 (MD041).
Prose wraps at 80 chars (MD013); tables and code blocks are exempt.

## Critical Pitfalls

1. **`nix.optimise` is nix-darwin only** — never set in
   `common/default.nix`, only in `systems/aarch64-darwin/`
2. **Nix flakes only see git-tracked files** — `git add` new files
   before `nixswitch` or builds silently miss them
3. **No NixOS support** — no `boot.*`, `services.*`,
   `virtualisation.*` modules
4. **Platform detection** — use
   `pkgs.stdenv.hostPlatform.isLinux`/`isDarwin` and `lib.mkIf`
5. **Cross-platform paths** — use `xdg.configFile` not
   hardcoded `Library/Application Support/`
6. **ZSH uses `initContent`** not deprecated `initExtra`
7. **State versions rarely change** — `common/versions.nix`
   controls backward compat, update only after migration guides
8. **Imports can't depend on pkgs** — use `lib.mkIf` inside
   modules, not `lib.optionals` in import lists (infinite recursion)
9. **`/etc/static` must be a symlink** — if it is ever a real
   directory, activation nests a link inside it, links nothing into
   `/etc` and still exits 0 (no `nix.conf`, stock `/etc/zshrc`).
   Check `ls -la /etc/static` and `nix store info` (`Trusted: 1`)
   when system settings seem ignored, especially after macOS upgrades

## Extending a host

Both builders take `extraModules` for host-specific additions: darwin
modules for `mkDarwinSystem` (rick adds `vm-host.nix`), home-manager
modules for `mkHomeManagerConfig`. `common/profiles/` holds only shared assets
(the wallpaper), not modules.

## Troubleshooting

```bash
nixswitch --show-trace    # Debug macOS build issues
nixswitch --show-trace    # Debug Linux build issues (same command)
sudo darwin-rebuild rollback    # macOS emergency rollback
home-manager --rollback         # Linux emergency rollback
nix-clean                       # Manual cleanup (keeps 7 days; nix.gc runs weekly on macOS)
```
