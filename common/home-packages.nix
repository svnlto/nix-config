{ pkgs, lib, ... }:

let
  packages = import ./packages.nix { inherit pkgs; };
  inherit (pkgs.stdenv.hostPlatform) isLinux;
in
{
  imports = [
    ./neovim
    ./ghostty
    ./lazygit
    ./k9s
    ./gh-dash
  ];

  home.packages = packages.corePackages ++ lib.optionals isLinux packages.devPackages;

  # jdtls needs Java 21+; a project's devbox or flake JDK still wins on PATH.
  programs.java = {
    enable = isLinux;
    package = pkgs.jdk25;
  };
}
