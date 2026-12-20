{
  lib,
  pkgs,
  username,
  ...
}:

let
  home = "/Users/${username}";

  # Busy dev trees: indexing them keeps mds hot. Raycast file search needs the
  # rest of the index, so Spotlight stays on.
  exclusions = [
    "${home}/projects"
    "${home}/go"
    "${home}/Library/Application Support/Claude"
    "${home}/Library/Application Support/com.apple.container"
  ];

  # The System Settings > Spotlight > Search Privacy list. No CLI or nix-darwin
  # option manages it, and `.metadata_never_index` is ignored on macOS 27.
  plist = "/System/Volumes/Data/.Spotlight-V100/VolumeConfiguration.plist";
  plutil = "/usr/bin/plutil";
  jq = lib.getExe pkgs.jq;

  addExclusion = path: ''
    if ! ${plutil} -extract Exclusions json -o - "${plist}" \
      | ${jq} -e --arg p ${lib.escapeShellArg path} 'any(.[]; . == $p)' >/dev/null; then
      ${plutil} -insert Exclusions -string ${lib.escapeShellArg path} -append "${plist}"
      changed=1
    fi
  '';

  # Additive only: dropping a path here leaves it excluded until removed in System Settings.
  spotlightScript = pkgs.writeShellScript "spotlight-exclusions" ''
    set -euo pipefail
    changed=0
    ${plutil} -extract Exclusions json -o /dev/null "${plist}" 2>/dev/null \
      || ${plutil} -insert Exclusions -array "${plist}"
    ${lib.concatMapStringsSep "\n" addExclusion exclusions}
    if [ "$changed" = 1 ]; then killall mds || true; fi
  '';
in
{
  system.activationScripts.postActivation.text = lib.mkAfter ''
    echo "==== Configuring Spotlight exclusions ====" >&2
    if [ -f "${plist}" ]; then
      # A protected-file denial must not fail activation.
      ${spotlightScript} || echo "spotlight: could not update exclusions" >&2
    fi
  '';
}
