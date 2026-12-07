{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  # Rust binaries. Built here so no cargo toolchain is needed in the profile.
  # herdr-plugin.toml points at ./target/release/<bin> relative to the plugin
  # root, so the linked tree has to keep the cargo layout.
  buildRustPlugin =
    {
      pname,
      src,
      bin,
    }:
    pkgs.rustPlatform.buildRustPackage {
      inherit pname src;
      version = (builtins.fromTOML (builtins.readFile "${src}/Cargo.toml")).package.version;
      cargoLock.lockFile = "${src}/Cargo.lock";

      postInstall = ''
        install -Dm444 ${src}/herdr-plugin.toml $out/herdr-plugin.toml
        mkdir -p $out/target/release
        ln -s $out/bin/${bin} $out/target/release/${bin}
      '';
    };
in
{
  xdg.configFile = {
    "herdr/plugins/jj-workspace".source = buildRustPlugin {
      pname = "herdr-plugin-jj-workspace";
      src = inputs.herdr-plugin-jj-workspace;
      bin = "jj-workspace";
    };
    "herdr/plugins/muster".source = buildRustPlugin {
      pname = "herdr-muster";
      src = inputs.herdr-plugin-muster;
      bin = "herdr-muster";
    };
    # Pure bash + jq, no build step — the input tree is already the plugin root.
    "herdr/plugins/jj-status".source = inputs.herdr-plugin-jj-status;
  };

  # `herdr plugin link` resolves to the store path, so re-link after every switch.
  # After installPackages too: on a fresh devbox the profile's herdr only exists then.
  home.activation.herdrPluginLink =
    lib.hm.dag.entryAfter
      [
        "linkGeneration"
        "installPackages"
      ]
      ''
        # Homebrew herdr on rick, the profile's own herdr on Linux (devbox).
        herdr=$(command -v herdr || true)
        for candidate in /opt/homebrew/bin/herdr "${config.home.profileDirectory}/bin/herdr"; do
          [ -n "$herdr" ] || { [ -x "$candidate" ] && herdr=$candidate; }
        done
        if [ -n "$herdr" ]; then
          for p in jj-status jj-workspace muster; do
            run "$herdr" plugin link "${config.xdg.configHome}/herdr/plugins/$p" >/dev/null 2>&1 \
              || echo "herdrPluginLink: linking $p failed" >&2
          done
        fi
      '';
}
