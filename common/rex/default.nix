{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (pkgs.stdenv.hostPlatform) isDarwin;
in
{
  xdg.configFile = {
    "rex/init.lua".source = ./init.lua;
    # Other machines' screens are looked at from the Macs only.
    "rex/glance.lua" = lib.mkIf isDarwin { source = "${pkgs.rex-glance}/share/rex-glance/glance.lua"; };
  };

  # glance.lua runs the binary from this path unless told otherwise.
  home.file.".local/bin/rex-glance" = lib.mkIf isDarwin { source = lib.getExe pkgs.rex-glance; };

  # `rex terminfo setup` cannot edit a Nix-managed ~/.ssh/config; Darwin's Include is in common/ssh.
  programs.ssh.includes = lib.mkIf pkgs.stdenv.hostPlatform.isLinux (
    lib.mkBefore [ "${config.home.homeDirectory}/.config/rex/ssh_config" ]
  );
}
