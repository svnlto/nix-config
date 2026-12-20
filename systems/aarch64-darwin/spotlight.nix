{ lib, pkgs, ... }:

let
  mdutil = "/usr/bin/mdutil";

  # Raycast keeps its own app and file index; nothing here uses Spotlight's.
  volumes = [
    "/"
    "/System/Volumes/Data"
  ];

  disableIndexing = volume: ''
    if ${mdutil} -s ${lib.escapeShellArg volume} 2>/dev/null | grep -q "Indexing enabled"; then
      ${mdutil} -i off ${lib.escapeShellArg volume} >/dev/null
      ${mdutil} -E ${lib.escapeShellArg volume} >/dev/null
    fi
  '';

  spotlightScript = pkgs.writeShellScript "spotlight-off" ''
    set -euo pipefail
    ${lib.concatMapStringsSep "\n" disableIndexing volumes}
  '';
in
{
  system.activationScripts.postActivation.text = lib.mkAfter ''
    echo "==== Disabling Spotlight indexing ====" >&2
    ${spotlightScript} || echo "spotlight: could not disable indexing" >&2
  '';
}
