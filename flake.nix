{
  description = "Cross-platform Nix configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    # Separately-pinned channel for hand-picked fresh tools (see
    # common/overlays/fresh-tools.nix). Advance independently of the
    # stable base with `nix flake update nixpkgs-unstable`.
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:LnL7/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Claude Code skill sources. flake=false: consumed as plain source
    # trees by common/claude-code. Locked in flake.lock (rev + hash) and
    # bumped via `nix flake update` / Renovate lock maintenance, so they
    # can't drift silently the way inline fetchFromGitHub pins do.
    cc-terraform-skill = {
      url = "github:antonbabenko/terraform-skill";
      flake = false;
    };
    # A flake (not flake=false): the devbox profile builds herdr from it, and
    # common/claude-code still reads its source tree as a path.
    cc-herdr = {
      url = "github:ogulcancelik/herdr";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    cc-elements-of-style = {
      url = "github:obra/the-elements-of-style";
      flake = false;
    };
    cc-tui-design = {
      url = "github:gfargo/tui-design-skill";
      flake = false;
    };
    cc-splunk-agent-skills = {
      url = "github:splunk/splunk-agent-skills";
      flake = false;
    };

    # Herdr plugin sources. flake=false: consumed by common/herdr/plugins.nix
    # and pinned in flake.lock like the skill inputs above.
    herdr-plugin-jj-workspace = {
      url = "github:NathanFlurry/herdr-plugin-jj-workspace";
      flake = false;
    };
    herdr-plugin-jj-status = {
      url = "github:mroth/herdr-jj-status";
      flake = false;
    };
    herdr-plugin-muster = {
      url = "github:marcoskichel/herdr-muster";
      flake = false;
    };
  };

  outputs =
    inputs@{
      self,
      nix-darwin,
      nixpkgs,
      home-manager,
      ...
    }:
    let
      # Default username across all configurations
      defaultUsername = "svenlito";

      # Username validation - ensures valid UNIX username format
      validateUsername =
        username:
        assert username != null && username != "" || throw "Username cannot be null or empty";
        assert
          builtins.match "^[a-z_][a-z0-9_-]*[$]?$" username != null
          || throw "Username '${username}' is not a valid UNIX username (must start with lowercase letter or underscore, contain only lowercase letters, digits, underscores, and hyphens)";
        username;

      # Overlay pulling hand-picked tools from the separately-pinned
      # nixpkgs-unstable input. Maintained in common/overlays/fresh-tools.nix.
      freshToolsOverlay = import ./common/overlays/fresh-tools.nix { inherit inputs; };

      # Utility function to create nixpkgs for different systems
      mkNixpkgs =
        system:
        import nixpkgs {
          inherit system;
          config.allowUnfree = true;
          overlays = [ freshToolsOverlay ];
        };

      # Abstracted macOS configuration function
      mkDarwinSystem =
        {
          hostname,
          username,
          system ? "aarch64-darwin",
          extraModules ? [ ],
        }:
        let
          validUsername = validateUsername username;
        in
        nix-darwin.lib.darwinSystem {
          inherit system;
          modules = [
            ./common
            ./systems/${system}
            {
              networking.hostName = hostname;
              # nix-darwin builds its own pkgs, so apply the overlay here too.
              nixpkgs.overlays = [ freshToolsOverlay ];
            }

            # Home Manager integration
            home-manager.darwinModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                # Keeps HM packages in ~/.nix-profile (ahead of the system profile on PATH), not /etc/profiles/per-user.
                useUserPackages = false;
                extraSpecialArgs = {
                  inherit inputs;
                  username = validUsername;
                };
                backupFileExtension = "backup";
                users.${validUsername} = import ./systems/${system}/home.nix;
              };
            }
          ]
          ++ extraModules;
          specialArgs = {
            inherit inputs self hostname;
            username = validUsername;
          };
        };

      # Abstracted Home Manager configuration function for Linux
      mkHomeManagerConfig =
        {
          username,
          homeDirectory ? "/home/${username}",
          system ? "aarch64-linux",
          extraModules ? [ ],
        }:
        let
          validUsername = validateUsername username;
          validSystems = [
            "x86_64-linux"
            "aarch64-linux"
          ];
        in
        assert nixpkgs.lib.assertMsg (builtins.elem system validSystems)
          "Invalid system '${system}'. Must be one of: ${nixpkgs.lib.concatStringsSep ", " validSystems}";
        home-manager.lib.homeManagerConfiguration {
          pkgs = mkNixpkgs system;
          modules = [
            ./systems/aarch64-linux
            # username and stateVersion are owned by common/home-manager-base.nix;
            # homeDirectory is the one value this builder supplies.
            { home = { inherit homeDirectory; }; }
          ]
          ++ extraModules;
          extraSpecialArgs = {
            inherit inputs;
            username = validUsername;
          };
        };
    in
    {
      # macOS configurations
      darwinConfigurations = {
        "rick" = mkDarwinSystem {
          hostname = "rick";
          username = defaultUsername;
          extraModules = [
            ./systems/aarch64-darwin/homebrew/personal.nix
            ./systems/aarch64-darwin/vm-host.nix
            # herdr itself is a rick-only brew (homebrew/personal.nix).
            { home-manager.sharedModules = [ ./common/herdr ]; }
            # Jetify devbox CLI: the one dev tool rick keeps outside the devbox machine.
            (
              { pkgs, ... }:
              {
                environment.systemPackages = [ pkgs.devbox ];
              }
            )
          ];
        };
        "schwifty" = mkDarwinSystem {
          hostname = "schwifty";
          username = defaultUsername;
          extraModules = [
            ./systems/aarch64-darwin/homebrew/schwifty.nix
          ];
        };
        # morty (Zscaler VM) is NOT nix-managed — it's a plain appliance (ZCC +
        # sshd + guest agent) built by packer from a stock base; see
        # systems/aarch64-darwin/vm/.
      };

      # Linux Home Manager configurations
      homeConfigurations = {
        # Minimal server/container configs
        minimal-x86 = mkHomeManagerConfig {
          username = defaultUsername;
          system = "x86_64-linux";
        };
        minimal-arm = mkHomeManagerConfig {
          username = defaultUsername;
          system = "aarch64-linux";
        };
        # Personal dev machine: an Apple container machine on rick
        # (`just devbox-up`).
        devbox = mkHomeManagerConfig {
          username = defaultUsername;
          system = "aarch64-linux";
          extraModules = [ ./systems/aarch64-linux/devbox.nix ];
        };
        # The same profile on an existing x86 Ubuntu host
        # (`just devbox-up-remote`).
        devbox-x86 = mkHomeManagerConfig {
          username = defaultUsername;
          system = "x86_64-linux";
          extraModules = [ ./systems/aarch64-linux/devbox.nix ];
        };
      };

      # `nix flake check` ignores darwin/home configurations, so expose each
      # host's toplevel here to have it evaluated.
      checks = {
        aarch64-darwin = nixpkgs.lib.mapAttrs (
          _: host: host.config.system.build.toplevel
        ) self.darwinConfigurations;
        x86_64-linux = {
          minimal-x86 = self.homeConfigurations.minimal-x86.activationPackage;
          devbox-x86 = self.homeConfigurations.devbox-x86.activationPackage;
        };
        aarch64-linux = {
          minimal-arm = self.homeConfigurations.minimal-arm.activationPackage;
          devbox = self.homeConfigurations.devbox.activationPackage;
        };
      };

      # Development shells
      devShells =
        let
          mkDevShell =
            system:
            let
              pkgs = mkNixpkgs system;
            in
            pkgs.mkShell {
              buildInputs = with pkgs; [
                nixfmt
                statix
                deadnix
                nil
                zsh
                git
                pre-commit
                markdownlint-cli
                nodejs
                just
              ];
              shellHook = ''
                echo "🛠️ Nix config dev (${system})"
                # Only exec zsh if running interactively (not with --command)
                if [ -z "$*" ] && [ -t 0 ] && command -v zsh >/dev/null 2>&1; then
                  exec zsh
                fi
              '';
            };
        in
        nixpkgs.lib.genAttrs
          [
            "aarch64-darwin"
            "aarch64-linux"
            "x86_64-linux"
          ]
          (system: {
            default = mkDevShell system;
          });
    };
}
