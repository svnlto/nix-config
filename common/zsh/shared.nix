let
  constants = import ../constants.nix;
in
rec {
  aliases = {
    c = "clear";

    ll = "eza --long --header --links --group-directories-first --color-scale --time-style=iso --all --git";
    lt = "eza --tree --level=2 --group-directories-first --git";

    vim = "nvim";
    cat = "bat -p";
    md = "glow -p";
    tree = "tree -C";

    # User profiles, then root's for system generations (skipped where there is no system profile).
    nix-clean = "echo '🧹 Starting cleanup...' && nix-collect-garbage --delete-older-than 7d && { [ ! -e /nix/var/nix/profiles/system ] || sudo nix-collect-garbage --delete-older-than 7d; } && echo '✨ Quick cleanup complete'";
    nix-clean-deep = "echo '🧹 Starting deep cleanup...' && nix-collect-garbage -d && { [ ! -e /nix/var/nix/profiles/system ] || sudo nix-collect-garbage -d; } && nix store optimise && echo '✨ Deep cleanup complete'";

    nix-update = "nix flake update --flake ~/.config/nix";
    nix-upgrade = "nix flake update --flake ~/.config/nix && nixswitch";

    ports = "sudo lsof -i -P -n | grep LISTEN";

    ghd = "gh-dash";

    k = "kubectl";

    gst = "git status";
    gco = "git checkout";
    gcb = "git checkout -b";
    gb = "git branch";
    gp = "git push";
    gl = "git pull";
    ga = "git add";
    gaa = "git add --all";
    gc = "git commit";
    gcm = "git commit -m";
    gca = "git commit --amend";
    gd = "git diff";
    gds = "git diff --staged";
    glog = "git log --oneline --decorate --graph";
    gloga = "git log --oneline --decorate --graph --all";
    gm = "git merge";
    grb = "git rebase";
  };

  historyConfig = {
    size = constants.history.shellHistorySize;
    save = constants.history.shellHistorySize;
    path = "$HOME/.zsh_history";
    ignoreAllDups = true;
    share = true;
    extended = true;
    expireDuplicatesFirst = true;
  };

  autosuggestionConfig = {
    enable = true;
    strategy = [
      "history"
      "completion"
    ];
  };

  # share_history and HIST_EXPIRE_DUPS_FIRST come from historyConfig — don't repeat them.
  historyOptions = ''
    setopt hist_reduce_blanks
    setopt APPEND_HISTORY
  '';

  options = ''
    setopt auto_cd
    setopt auto_list
    setopt auto_menu
    setopt always_to_end
    setopt complete_in_word
  '';

  sessionVariables = {
    DIRENV_LOG_FORMAT = ""; # silences direnv
    K9S_CONFIG_DIR = "$HOME/.config/k9s"; # XDG path on all platforms
    NPM_CONFIG_PREFIX = "$HOME/.npm-global";
    TF_PLUGIN_CACHE_DIR = "$HOME/.terraform.d/plugin-cache"; # read by terraform and tofu
    GLAB_DUO_CLI_AUTO_RUN = "true";
    LANG = "en_GB.UTF-8";
    LC_ALL = "en_GB.UTF-8";
    FZF_DEFAULT_OPTS = "--color=16";
  };

  sessionPath = [
    "$HOME/.local/bin" # pipx-installed Python tools
    "$HOME/.npm-global/bin"
    "$HOME/.bin"
  ];

  completion = ''
    zstyle ":completion:*" menu select
    zstyle ":completion:*" group-name ""
    zstyle ":completion:*:default" list-colors "''${(s.:.)LS_COLORS}"

    zstyle ":completion:*" use-cache on
    zstyle ":completion:*" cache-path ~/.cache/zsh
  '';

  keybindings = ''
    bindkey '\e[A' history-search-backward
    bindkey '\e[B' history-search-forward
  '';

  tools = ''
    # ANSI LS_COLORS for eza; reverse video (7) puts the terminal background on the colour
    export LS_COLORS="di=34:ln=36:so=35:pi=33:ex=31:bd=34;40:cd=34;40:su=7;31:sg=7;34:tw=7;32:ow=7;33:*.md=32:*.json=33:*.nix=34:*.lua=36:*.yaml=35"

    # Skipped in Claude Code — the cd override confuses the agent
    if command -v zoxide >/dev/null 2>&1 && [[ "$CLAUDECODE" != "1" ]]; then
      eval "$(zoxide init zsh)"
      alias cd=z
    fi

    # Process substitution corrupts the Claude Code shell snapshot
    if command -v fzf >/dev/null 2>&1 && [[ -z "$CLAUDE_CODE_SESSION" ]]; then
      source <(fzf --zsh)
    fi

    if command -v carapace >/dev/null 2>&1 && [[ -z "$CLAUDE_CODE_SESSION" ]]; then
      source <(carapace _carapace zsh)
    fi
  '';

  functions = ''
    # Strips quarantine and ad-hoc re-signs a macOS app
    unquarantine() {
      local target="''${1:?Usage: unquarantine <path or App Name>}"
      if [[ "$target" != */* ]]; then
        target="/Applications/''${target}.app"
      fi
      if [[ ! -e "$target" ]]; then
        echo "Not found: $target" >&2
        return 1
      fi
      xattr -cr "$target" && codesign --force --deep --sign - "$target"
      echo "Unquarantined: $target"
    }
  '';
}
