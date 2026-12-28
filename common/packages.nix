{ pkgs }:
let
  inherit (pkgs) python3Packages;

  copier-template-extensions = python3Packages.buildPythonPackage rec {
    pname = "copier-template-extensions";
    version = "0.3.4";
    format = "wheel";
    src = python3Packages.fetchPypi {
      pname = "copier_template_extensions";
      inherit version format;
      dist = "py3";
      python = "py3";
      hash = "sha256-gcZq3y2/d77fjK+G1ElFSLKUZxzbJ29jcOsRH0Dzizk=";
    };
    # Its only dependency is copier itself, which the wrapping copier env already provides.
    dontCheckRuntimeDeps = true;
  };

  # A withPackages env, not toPythonApplication: template tasks run
  # `_copier_python` (sys.executable), which only the env's python wrapper
  # points at an interpreter that has copier's deps. Only bin/copier is exposed
  # so the env's python3 stays off PATH.
  copierEnv = pkgs.python3.withPackages (ps: [
    ps.copier
    copier-template-extensions
  ]);
  copierWithExtensions = pkgs.runCommand "copier-${python3Packages.copier.version}" { } ''
    mkdir -p $out/bin
    ln -s ${copierEnv}/bin/copier $out/bin/copier
  '';
in
rec {
  corePackages = with pkgs; [
    oh-my-posh
    eza
    zoxide
    bat
    glow
    nixfmt
    diff-so-fancy
    nerd-fonts.hack
    carapace
    ack
    ripgrep
    fzf
    curl
    wget
    gh
    glab
    lazygit
    direnv
    fd
    jq
    gnused
    # Neovim: mason LSPs run on node, nil_ls uses the system nil, treesitter needs the CLI.
    nodejs_26
    nil
    tree-sitter
  ];

  # Linux profiles only: development happens in devbox, not on the Macs.
  devPackages = with pkgs; [
    gh-dash
    pipx
    k9s
    awscli2
    home-manager
    htop
    fastfetch
    docker-compose
    shellcheck
    unzip
    gcc
    devbox
    copierWithExtensions
    spec-kit
    yq-go
    go
  ];

  darwinSystemPackages = with pkgs; [
    git
    tree
  ];
}
