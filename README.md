# Cross-Platform Nix Configuration

Declarative development environment for macOS (nix-darwin) and Linux
(home-manager). ARM64-first, optimized for Apple Silicon and ARM
cloud instances.

## Quick Start

### macOS (Apple Silicon)

```bash
sh <(curl -L https://nixos.org/nix/install)
git clone https://github.com/svnlto/nix-config.git ~/.config/nix
cd ~/.config/nix
sudo darwin-rebuild switch --flake .#$(scutil --get LocalHostName)

# After first install, the nixswitch alias is available:
nixswitch
```

### Linux (Server/Container)

```bash
sh <(curl -L https://nixos.org/nix/install) --daemon
git clone https://github.com/svnlto/nix-config.git ~/.config/nix
cd ~/.config/nix
nix run home-manager -- switch --flake .#minimal-x86   # x86_64
nix run home-manager -- switch --flake .#minimal-arm   # ARM64

# After first install, the nixswitch function is available:
nixswitch
```

## Commands

```bash
nixswitch                # Apply config (auto-detects platform)
nix develop              # Dev shell with nixfmt, statix, deadnix, nil
nix flake check --all-systems  # Evaluate every host
nixswitch --show-trace   # Debug build failures
```

## Structure

```text
flake.nix                    # Entry point — darwinConfigurations + homeConfigurations
common/
  packages.nix               # All package definitions (core, dev, darwin)
  home-manager-base.nix      # Shared HM config base
  programs/default.nix       # Shared programs (direnv, gh, zsh)
  claude-code/               # Claude Code settings, hooks, commands, skills
  neovim/ zsh/ git/ ssh/     # Tool configurations
  ghostty/ lazygit/          # Terminal configs (ghostty macOS-only)
  profiles/                  # Shared assets (wallpaper)
systems/
  aarch64-darwin/            # macOS: homebrew, defaults, dock
  aarch64-linux/             # Linux: minimal container config
```

## Available Configurations

| Config | Target |
|--------|--------|
| `#rick` | macOS (auto-detected via hostname) |
| `#minimal-x86` | x86_64 Linux (Docker, servers) |
| `#minimal-arm` | ARM64 Linux (EC2, cloud) |

## Adding a Host

```nix
# flake.nix — macOS
"hostname" = mkDarwinSystem {
  hostname = "hostname";
  username = "username";
};

# flake.nix — Linux
"config-name" = mkHomeManagerConfig {
  username = "username";
  extraModules = [ ./path/to/extra-module.nix ];  # optional
};
```

## Key Design Decisions

- **Shared-first**: All cross-platform config lives in `common/`,
  platform dirs are minimal
- **Hybrid package management**: Nix for CLI tools, Homebrew for macOS GUI apps
- **Catppuccin Latte/Mocha**: Follows macOS light/dark across Ghostty, herdr,
  Neovim and the prompt
- **Pre-commit hooks**: nixfmt, statix, deadnix, flake-check
- **1Password SSH**: Agent integration for key management
- **Profiles**: Opt-in modules that extend without polluting the base config

## Maintenance

```bash
nix flake update             # Update all inputs
nix-clean                    # Garbage collect (keeps 7 days)
sudo darwin-rebuild rollback # macOS rollback
home-manager --rollback      # Linux rollback
```

See [CLAUDE.md](./CLAUDE.md) for detailed development guidance.
