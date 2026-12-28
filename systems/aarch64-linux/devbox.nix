# devbox: the personal dev machine (Apple container machine on rick, or an
# existing x86 Ubuntu host as devbox-x86). The minimal profile plus herdr, SSH
# and signing through the agent forwarded from rick, and disk housekeeping for a
# sparse disk that only shrinks on fstrim.
{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

let
  sharedZsh = import ../../common/zsh/shared.nix;
in
{
  imports = [ ../../common/herdr ];

  home = {
    # claude-code and pre-commit come from Homebrew on rick.
    packages = [
      inputs.cc-herdr.packages.${pkgs.stdenv.hostPlatform.system}.herdr
      pkgs.claude-code
      pkgs.pre-commit
    ];

    # Nix adds these only for login shells; `ssh devbox <cmd>` runs a plain zsh.
    sessionPath = [
      "${config.home.profileDirectory}/bin"
      "/nix/var/nix/profiles/default/bin"
    ];

    # nixswitch and `just switch` read this to pick the devbox profile over minimal.
    sessionVariables.HM_FLAKE_PROFILE =
      if pkgs.stdenv.hostPlatform.isx86_64 then "devbox-x86" else "devbox";

    file.".ssh/keys" = {
      source = ../../common/ssh/keys;
      recursive = true;
    };
  };

  programs = {
    ssh = {
      includes = [ "~/.ssh/config.local" ];
      settings = {
        # The shared Linux block points at a local 1Password socket, which
        # would shadow the agent forwarded from rick.
        "*".IdentityAgent = lib.mkForce "SSH_AUTH_SOCK";
        "github.com" = {
          IdentityFile = "~/.ssh/keys/github.pub";
          IdentitiesOnly = true;
        };
        "ssh.dev.azure.com" = {
          IdentityFile = "~/.ssh/keys/azure-devops.pub";
          IdentitiesOnly = true;
        };
      };
    };

    git = {
      signing.signByDefault = lib.mkForce true;
      settings.gpg.ssh.program = lib.mkForce "${pkgs.openssh}/bin/ssh-keygen";
    };

    zsh.shellAliases.nix-clean = lib.mkForce "${sharedZsh.aliases.nix-clean} && docker system prune -f";
  };

  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 7d";
  };
}
