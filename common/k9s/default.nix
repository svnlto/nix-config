{ config, ... }:

{
  xdg.configFile = {
    # Out-of-store symlinks so k9s can write back to config and aliases
    "k9s/config.yaml".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nix/common/k9s/config.yaml";

    "k9s/aliases.yaml".source =
      config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nix/common/k9s/aliases.yaml";

    # tcell names map to ANSI slots 0-15, so the terminal theme supplies light/dark shades.
    "k9s/skins/terminal.yaml".text = ''
      k9s:
        body:
          fgColor: default
          bgColor: default
          logoColor: purple
        prompt:
          fgColor: default
          bgColor: default
          suggestColor: navy
        help:
          fgColor: default
          bgColor: default
          sectionColor: green
          keyColor: navy
          numKeyColor: maroon
        frame:
          title:
            fgColor: teal
            bgColor: default
            highlightColor: purple
            counterColor: olive
            filterColor: green
          border:
            fgColor: purple
            focusColor: blue
          menu:
            fgColor: default
            keyColor: navy
            numKeyColor: maroon
          crumbs:
            fgColor: default
            bgColor: default
            activeColor: fuchsia
          status:
            newColor: navy
            modifyColor: blue
            addColor: green
            pendingColor: yellow
            errorColor: red
            highlightColor: aqua
            killColor: purple
            completedColor: gray
        info:
          fgColor: yellow
          sectionColor: default
        views:
          table:
            fgColor: default
            bgColor: default
            cursorFgColor: default
            cursorBgColor: black
            markColor: fuchsia
            header:
              fgColor: olive
              bgColor: default
              sorterColor: aqua
          xray:
            fgColor: default
            bgColor: default
            cursorColor: black
            cursorTextColor: default
            graphicColor: purple
          charts:
            bgColor: default
            chartBgColor: default
            dialBgColor: default
            defaultDialColors:
              - green
              - red
            defaultChartColors:
              - green
              - red
            resourceColors:
              cpu:
                - purple
                - navy
              mem:
                - olive
                - yellow
          yaml:
            keyColor: navy
            valueColor: default
            colonColor: white
          logs:
            fgColor: default
            bgColor: default
            indicator:
              fgColor: blue
              bgColor: default
              toggleOnColor: green
              toggleOffColor: white
        dialog:
          fgColor: olive
          bgColor: default
          buttonFgColor: default
          buttonBgColor: default
          buttonFocusFgColor: default
          buttonFocusBgColor: black
          labelFgColor: fuchsia
          fieldFgColor: default
    '';
  };
}
