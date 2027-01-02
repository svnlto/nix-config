# Tools taken from the `nixpkgs-unstable` input instead of the pinned stable
# nixpkgs. Advance them with `nix flake update nixpkgs-unstable`.
{ inputs }:
_final: prev:
let
  unstable = import inputs.nixpkgs-unstable {
    inherit (prev.stdenv.hostPlatform) system;
    config.allowUnfree = true;
  };

  freshTools = [
    "devbox"
    "glab"
    "spec-kit"
  ];
in
builtins.listToAttrs (
  map (name: {
    inherit name;
    value = unstable.${name};
  }) freshTools
)
// {
  # The wheel is named specify-cli, which nixpkgs' metadata check rejects for a package called spec-kit.
  spec-kit = unstable.spec-kit.overridePythonAttrs (_: {
    dontCheckPythonMetadata = true;
  });

  # Built here because it needs a newer Go than stable nixpkgs has.
  rex-glance = unstable.buildGoModule {
    pname = "rex-glance";
    version = inputs.rex-glance.shortRev;
    src = inputs.rex-glance;
    vendorHash = "sha256-5NFjKo59hfV0Y+2pQ+1URJHrIZu6DsuABrA93Q3v7gY=";
    patches = [
      # Upstream asks for a password before it connects; the devbox screen is served without one.
      ../rex/glance-no-login.patch
      # Upstream starts the pane on the host of the session it is run from, which has no rex-glance.
      ../rex/glance-local-pane.patch
      # Upstream draws 32 shades a channel to save data, which tints dark greys; --slow still does.
      ../rex/glance-full-colour.patch
    ];
    postInstall = "install -Dm644 glance.lua $out/share/rex-glance/glance.lua";
    meta.mainProgram = "rex-glance";
  };
}
