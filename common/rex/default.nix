{
  config,
  lib,
  pkgs,
  ...
}:

{
  xdg.configFile."rex/init.lua".source = ./init.lua;

  # `rex terminfo setup` cannot edit a Nix-managed ~/.ssh/config; Darwin's Include is in common/ssh.
  programs.ssh.includes = lib.mkIf pkgs.stdenv.hostPlatform.isLinux (
    lib.mkBefore [ "${config.home.homeDirectory}/.config/rex/ssh_config" ]
  );
}
