{ username, ... }:

{
  imports = [
    ../../common/home-manager-base.nix
    ../../common/git
    ../../common/ssh
  ];

  # macOS-specific home directory
  home.homeDirectory = "/Users/${username}";

  # macOS-specific shell aliases
  programs.zsh.shellAliases = {
    nixswitch = "sudo /run/current-system/sw/bin/darwin-rebuild switch --flake ~/.config/nix#$(scutil --get LocalHostName)";
    brewup = "brew update && brew upgrade && brew upgrade --cask --greedy";
  };
}
