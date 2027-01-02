{
  config,
  pkgs,
  lib,
  inputs,
  username,
  ...
}:
let
  # Claude Code reads global MCP definitions only from ~/.claude.json's top-level mcpServers key, not settings.json — so merge them there on switch.
  userMcpJson = pkgs.writeText "claude-user-mcp.json" (
    builtins.toJSON {
      mcpServers = {
        # Atlassian Rovo (Jira/Confluence): replaces the confluence-sync skill.
        # OAuth 2.1 runs interactively via /mcp on first use; tokens are stored by
        # Claude Code and survive the deep-merge, so no secret lives in nix.
        atlassian = {
          type = "http";
          url = "https://mcp.atlassian.com/v2/mcp";
        };
      };
    }
  );
  # Skill sources are flake inputs (flake=false) so rev + hash live in flake.lock.
  terraform-skill-repo = inputs.cc-terraform-skill;
  elements-of-style-repo = inputs.cc-elements-of-style;
  tui-design-repo = inputs.cc-tui-design;
  splunk-agent-skills-repo = inputs.cc-splunk-agent-skills;
  selectedSkills = pkgs.runCommand "claude-skills" { } ''
    mkdir -p $out
    cp -r ${terraform-skill-repo}/skills/terraform-skill $out/
    cp -r ${elements-of-style-repo}/skills/writing-clearly-and-concisely $out/
    cp -r ${tui-design-repo}/plugins/tui-design/skills/tui-design $out/
    cp -r ${splunk-agent-skills-repo}/skills/* $out/
    cp -r ${./skills}/* $out/
  '';
  inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;
  themeJson =
    base:
    pkgs.writeText "claude-theme-${base}.json" (
      builtins.toJSON {
        name = "System";
        inherit base;
      }
    );
  # Claude Code's "auto" theme cannot pick the ANSI variant for dark, so rewrite the live-reloaded theme file instead.
  syncTheme = pkgs.writeShellScript "claude-sync-theme" ''
    themes="$HOME/.claude/themes"
    if [ "$DARKMODE" = 1 ]; then src=${themeJson "dark-ansi"}; else src=${themeJson "light"}; fi
    mkdir -p "$themes"
    install -m 644 "$src" "$themes/.system.tmp" && mv -f "$themes/.system.tmp" "$themes/system.json"
  '';
in
{
  launchd.agents.claude-theme = lib.mkIf isDarwin {
    enable = true;
    config = {
      ProgramArguments = [
        (lib.getExe pkgs.dark-mode-notify)
        "${syncTheme}"
      ];
      RunAtLoad = true;
      KeepAlive = true;
    };
  };

  home.file = {
    # Out-of-store symlinks keep these writable at runtime and editable without a switch.
    ".claude/settings.json".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nix/common/claude-code/settings.json";

    ".claude/hooks/block-destructive.sh".source = ./hooks/block-destructive.sh;

    ".claude/hooks/pre-commit-on-edit.sh".source = ./hooks/pre-commit-on-edit.sh;

    ".claude/CLAUDE.md".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nix/common/claude-code/CLAUDE.md";

    ".claude/statusline-command.sh".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nix/common/claude-code/statusline-command.sh";

    # Linked file by file so the folder itself stays writable: `rex skill setup` puts Rex's skill beside these.
    ".claude/skills" = {
      source = selectedSkills;
      recursive = true;
    };

    ".claude/agents".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nix/common/claude-code/agents";

    ".claude/commands".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nix/common/claude-code/commands";

    ".claude/.keep".text = "";

    ".claude/themes/system.json" = lib.mkIf isLinux { source = themeJson "dark-ansi"; };

    # Owner's skill context files (vault path, team roles, house style) live in the private vault.
    ".claude/context" = lib.mkIf (isDarwin && username == "svenlito") {
      source = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/obsidian-vault/Meta/claude-context";
    };
  };

  home.activation = {
    # Deep-merge so our definitions win while oauth tokens, project history, and CLI-added servers survive.
    claudeUserMcpServers = config.lib.dag.entryAfter [ "writeBoundary" ] ''
      claudeConfig="${config.home.homeDirectory}/.claude.json"
      [ -e "$claudeConfig" ] || echo '{}' > "$claudeConfig"
      # Unique name: a fixed .claude.json.tmp vanished mid-merge while claude was running.
      tmp=$(mktemp "$claudeConfig.XXXXXX")
      if ${pkgs.jq}/bin/jq -s '.[0] * .[1]' "$claudeConfig" ${userMcpJson} > "$tmp"; then
        run mv $VERBOSE_ARG "$tmp" "$claudeConfig"
      else
        echo "claudeUserMcpServers: jq merge failed, leaving ~/.claude.json untouched" >&2
        rm -f "$tmp"
      fi
    '';

    # Granted via settings.local.json so the committed settings.json stays host-agnostic.
    claudeVaultDir = lib.mkIf (isDarwin && username == "svenlito") (
      config.lib.dag.entryAfter [ "writeBoundary" ] ''
        settingsLocal="${config.home.homeDirectory}/.claude/settings.local.json"
        vault="${config.home.homeDirectory}/obsidian-vault"
        [ -e "$settingsLocal" ] || echo '{}' > "$settingsLocal"
        if ${pkgs.jq}/bin/jq --arg d "$vault" \
          '.permissions.additionalDirectories = ((.permissions.additionalDirectories // []) + [$d] | unique)' \
          "$settingsLocal" > "$settingsLocal.tmp"; then
          run mv $VERBOSE_ARG "$settingsLocal.tmp" "$settingsLocal"
        else
          echo "claudeVaultDir: jq merge failed, leaving settings.local.json untouched" >&2
          rm -f "$settingsLocal.tmp"
        fi
      ''
    );
  };
}
