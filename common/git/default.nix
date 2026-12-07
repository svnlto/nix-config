{
  config,
  pkgs,
  ...
}:

let
  signingKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFYK1c6kxYT6FzMEqckP04e2unQgTvFPyNEFzT/q/eXR";
  opSshSign =
    if pkgs.stdenv.hostPlatform.isDarwin then
      "/Applications/1Password.app/Contents/MacOS/op-ssh-sign"
    else
      "/opt/1Password/op-ssh-sign";
in
{
  programs.git = {
    enable = true;

    settings = {
      user = {
        name = "Sven Lito";
        email = "me@svenlito.com";
      };

      init.defaultBranch = "main";
      pull.rebase = true;
      push.autoSetupRemote = true;

      core = {
        editor = "nvim";
        excludesfile = "~/.gitignore";
        autocrlf = "input";
        quotepath = false;
        compression = 9;
        pager = "diff-so-fancy | less --tabs=2 -RFX";
      };

      merge = {
        conflictstyle = "zdiff3";
      };

      diff = {
        colorMoved = "default";
      };

      rerere.enabled = true;
      help.autocorrect = 10;

      color = {
        diff = {
          meta = "yellow";
          frag = "magenta bold";
          commit = "yellow bold";
          old = "red bold";
          new = "green bold";
          whitespace = "red reverse";
        };
        "diff-highlight" = {
          oldNormal = "red bold";
          oldHighlight = "red bold 52";
          newNormal = "green bold";
          newHighlight = "green bold 22";
        };
      };
      gpg.ssh = {
        allowedSignersFile = "~/.ssh/allowed_signers";
        program = opSshSign;
      };

      # Cleans the committed blob only (working file keeps autoMode); scoped
      # to settings.json via .gitattributes.
      filter."strip-automode" = {
        clean = "${pkgs.jq}/bin/jq --indent 2 'del(.autoMode)'";
        smudge = "cat";
      };
    };

    includes = [
      {
        # case-insensitive: macOS APFS is case-insensitive, so the real dir may
        # be ~/Projects even when typed as ~/projects. Plain gitdir: is
        # case-sensitive and would silently not match.
        condition = "gitdir/i:~/projects/work/";
        path = "${config.home.homeDirectory}/.gitconfig-local";
      }
    ];

    signing = {
      key = signingKey;
      format = "ssh";
      # Linux hosts are containers/servers without 1Password's op-ssh-sign.
      signByDefault = pkgs.stdenv.hostPlatform.isDarwin;
    };
  };

  home.file.".gitignore".text = ''
    # OS files
    .DS_Store
    .DS_Store?
    ._*
    .Spotlight-V100
    .Trashes
    ehthumbs.db
    Thumbs.db

    # Editor files
    .vscode/
    .idea/
    *.swp
    *.swo
    *~

    # Environment files
    .env
    .env.local

    # Build artifacts
    node_modules/
    dist/
    build/
    target/

    # Logs
    *.log
    npm-debug.log*

    # Nix
    result
    result-*
  '';

  home.file.".ssh/allowed_signers".text = "me@svenlito.com ${signingKey}";
}
