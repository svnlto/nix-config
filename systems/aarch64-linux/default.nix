# Generic aarch64-linux Home Manager config for any Linux ARM64 environment (VMs, containers, cloud instances)
{
  pkgs,
  ...
}:

{
  imports = [
    ../../common/home-manager-base.nix
    ../../common/default.nix
    ../../common/git
    ../../common/ssh
  ];

  # homeDirectory is supplied by mkHomeManagerConfig in flake.nix.

  # Linux-specific nix settings
  nix = {
    package = pkgs.nix;
    settings.auto-optimise-store = true; # Linux can handle this better than macOS
  };

  # Linux-specific ZSH initialization
  programs.zsh.initContent = ''

    # nixswitch function - auto-detects architecture; HM_FLAKE_PROFILE
    # (set by a profile such as devbox) overrides the default target
    nixswitch() {
      ARCH=$(uname -m)

      case $ARCH in
        x86_64)
          home-manager switch --flake ~/.config/nix#''${HM_FLAKE_PROFILE:-minimal-x86}
          ;;
        aarch64|arm64)
          home-manager switch --flake ~/.config/nix#''${HM_FLAKE_PROFILE:-minimal-arm}
          ;;
        *)
          echo "❌ Unsupported architecture: $ARCH"
          return 1
          ;;
      esac
    }
  '';
}
