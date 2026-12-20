{ pkgs, lib, ... }:

let
  constants = import ../constants.nix;
in
{
  # GUI terminal — skip on Linux containers/servers
  # Theme files may set any option, so each mode carries its own opacity.
  home.file = lib.mkIf (!pkgs.stdenv.hostPlatform.isLinux) {
    ".config/ghostty/themes/Catppuccin Latte Glass".text = ''
      palette = 0=#bcc0cc
      palette = 1=#d20f39
      palette = 2=#40a02b
      palette = 3=#df8e1d
      palette = 4=#1e66f5
      palette = 5=#ea76cb
      palette = 6=#179299
      palette = 7=#5c5f77
      palette = 8=#acb0be
      palette = 9=#e7103f
      palette = 10=#46b02f
      palette = 11=#e49931
      palette = 12=#3878f6
      palette = 13=#ef95d7
      palette = 14=#19a1a8
      palette = 15=#6c6f85
      background = #eff1f5
      foreground = #4c4f69
      cursor-color = #dc8a78
      cursor-text = #eff1f5
      selection-background = #dc8a78
      selection-foreground = #eff1f5
      background-opacity = 0.92
    '';

    ".config/ghostty/themes/Catppuccin Mocha Glass".text = ''
      palette = 0=#45475a
      palette = 1=#f38ba8
      palette = 2=#a6e3a1
      palette = 3=#f9e2af
      palette = 4=#89b4fa
      palette = 5=#f5c2e7
      palette = 6=#94e2d5
      palette = 7=#bac2de
      palette = 8=#585b70
      palette = 9=#f7aec2
      palette = 10=#c2ecbf
      palette = 11=#fcd682
      palette = 12=#aeccfc
      palette = 13=#f398da
      palette = 14=#b1eae1
      palette = 15=#a6adc8
      background = #1e1e2e
      foreground = #cdd6f4
      cursor-color = #f5e0dc
      cursor-text = #1e1e2e
      selection-background = #f5e0dc
      selection-foreground = #1e1e2e
      background-opacity = 0.85
    '';

    ".config/ghostty/config".text = ''
      theme = light:Catppuccin Latte Glass,dark:Catppuccin Mocha Glass
      background-blur = 20

      font-family = "Hack Nerd Font Mono"
      font-size = 12
      font-thicken = true
      adjust-cell-height = 7
      adjust-cell-width = -1

      window-theme = system
      window-padding-y = 0
      macos-window-buttons = hidden
      macos-titlebar-proxy-icon = hidden
      title = " "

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
