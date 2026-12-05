{ pkgs, ... }:

let
  packages = import ./packages.nix { inherit pkgs; };
in
{
  imports = [
    ./neovim
    ./ghostty
    ./lazygit
    ./k9s
    ./gh-dash
  ];

  home.packages = packages.allCommonPackages;

  # jdtls needs Java 21+; a project's devbox or flake JDK still wins on PATH.
  programs.java = {
    enable = true;
    package = pkgs.jdk25;
  };
}
