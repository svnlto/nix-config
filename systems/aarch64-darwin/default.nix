{
  pkgs,
  lib,
  self,
  username,
  hostname,
  ...
}:

let
  versions = import ../../common/versions.nix;
  constants = import ../../common/constants.nix;
in
{
  imports = [
    ./homebrew/common.nix
    ./defaults.nix
    ./dock.nix
    ./spotlight.nix
  ];

  environment = {
    # macOS specific packages
    systemPackages =
      let
        packages = import ../../common/packages.nix { inherit pkgs; };
      in
      packages.darwinSystemPackages;

    # System-wide environment variables
    variables = {
      NIX_SSL_CERT_FILE = "/nix/var/nix/profiles/default/etc/ssl/certs/ca-bundle.crt";
    };

  };

  # macOS-specific Nix settings (experimental-features and trusted-users come
  # from common/default.nix; use-case-hack is a case-insensitive-APFS workaround
  # that belongs only on darwin).
  nix = {
    settings.use-case-hack = true;
    optimise.automatic = true;
    gc = {
      automatic = true;
      interval = {
        Weekday = 0;
        Hour = 3;
        Minute = 0;
      };
      options = "--delete-older-than ${toString constants.cleanup.generationRetentionDays}d";
    };
  };

  programs.zsh.enable = true;

  system = {
    configurationRevision = self.rev or self.dirtyRev or null;
    stateVersion = versions.darwinStateVersion;
    primaryUser = username;

    activationScripts = {
      postActivation.text = lib.mkAfter ''
        # No nix-darwin option for wallpaper. First run needs Automation (TCC)
        # approval; sets attached displays only.
        echo "==== Setting desktop wallpaper ====" >&2
        # || true: a TCC denial must not fail activation.
        su ${username} -c 'osascript -e "tell application \"System Events\" to set picture of every desktop to \"${../../common/profiles/wallpapers/bg.jpg}\""' >&2 || true
      '';

    };
  };

  # Enable Touch ID for sudo
  security.pam.services.sudo_local = {
    touchIdAuth = true;
    reattach = true;
  };

  nixpkgs.hostPlatform = "aarch64-darwin";

  networking.hostName = hostname;

  ids.gids.nixbld = 350;

  users.users.${username} = {
    description = username;
    shell = pkgs.zsh;
    home = "/Users/${username}";
  };
}
