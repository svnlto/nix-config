{ pkgs, lib, ... }:

let
  constants = import ../constants.nix;
in
{
  # GUI terminal — skip on Linux containers/servers
  home.file.".config/ghostty/config" = lib.mkIf (!pkgs.stdenv.hostPlatform.isLinux) {
    text = ''
      theme = Catppuccin Mocha

      font-family = "Hack Nerd Font Mono"
      font-size = 12
      font-thicken = true
      adjust-cell-height = 7
      adjust-cell-width = -1

      window-theme = dark
      window-padding-y = 0
      macos-window-buttons = hidden
      macos-titlebar-proxy-icon = hidden
      title = " "
      background-opacity = 0.85

      cursor-style-blink = true
      cursor-color = "#ff00ff"

      shell-integration = zsh
      shell-integration-features = cursor,sudo,title

      scrollback-limit = ${toString constants.history.scrollbackBytes}

      mouse-hide-while-typing = true

      ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
        macos-option-as-alt = true
      ''}
      confirm-close-surface = false
    '';
  };
}
