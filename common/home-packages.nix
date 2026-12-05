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
}
