{
  lib,
  pkgs,
  username,
  ...
}:

let
  dockutil = lib.getExe pkgs.dockutil;

  dockApps = [
    "/Applications/Ghostty.app"
    "/Applications/Dia.app"
    "/Applications/Claude.app"
    "/Applications/Obsidian.app"
    "/Applications/Granola.app"
  ];

  # Casks differ per host, so add only the apps actually installed.
  addApp = app: ''[ -e "${app}" ] && ${dockutil} --add "${app}" --no-restart'';

  dockScript = ''
    ${dockutil} --remove all --no-restart
    ${lib.concatMapStringsSep "\n" addApp dockApps}
    killall Dock || true
  '';
in
{
  system.activationScripts.postActivation.text = lib.mkAfter ''
    echo "==== Configuring Dock ====" >&2
    su ${username} -c '${dockScript}' >&2
  '';
}
