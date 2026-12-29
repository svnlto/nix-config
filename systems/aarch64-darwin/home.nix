{
  config,
  lib,
  username,
  ...
}:

let
  # Rebuildable data (VM disks, caches) that would churn every hourly backup.
  backupExclusions = map (p: "${config.home.homeDirectory}/${p}") [
    "Library/Application Support/com.apple.container"
    "Library/Application Support/Claude/vm_bundles"
    "go"
    ".npm"
    ".cache"
  ];
in
{
  imports = [
    ../../common/home-manager-base.nix
    ../../common/git
    ../../common/ssh
    ../../common/rex
  ];

  home = {
    # macOS-specific home directory
    homeDirectory = "/Users/${username}";

    # screencapture falls back to the Desktop when its folder (defaults.nix) is missing.
    file."Pictures/Screenshots/.keep".text = "";

    # Sticky exclusions live in an xattr: no root needed, and they follow the folder.
    activation.timeMachineExclusions = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      for p in ${lib.escapeShellArgs backupExclusions}; do
        if [ -e "$p" ] && ! /usr/bin/tmutil isexcluded "$p" | /usr/bin/grep -q '^\[Excluded\]'; then
          run /usr/bin/tmutil addexclusion "$p"
        fi
      done
    '';
  };

  # macOS-specific shell aliases
  programs.zsh.shellAliases = {
    nixswitch = "sudo /run/current-system/sw/bin/darwin-rebuild switch --flake ~/.config/nix#$(scutil --get LocalHostName)";
    brewup = "brew update && brew upgrade && brew upgrade --cask --greedy";
  };
}
