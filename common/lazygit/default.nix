{ config, ... }:

let
  configFile = "${config.xdg.configHome}/lazygit/config.yml";
in
{
  # lazygit reads ~/Library/Application Support on macOS, not ~/.config.
  home.sessionVariables.LG_CONFIG_FILE = configFile;

  xdg.configFile."lazygit/config.yml".text = ''
    gui:
      theme:
        activeBorderColor:
          - blue
          - bold

      language: 'en'
      timeFormat: '02 Jan 06 15:04 MST'
      showRandomTip: false
      showCommandLog: false

    git:
      diffRenderers:
        - colorArg: always
          command: diff-so-fancy
      log:
        showGraph: 'when-maximised'

    customCommands:
      - key: 'P'
        command: 'git push --force-with-lease'
        description: 'Force push with lease'
        context: 'global'
      - key: 'a'
        command: 'git add .'
        description: 'Add all files'
        context: 'files'
  '';
}
