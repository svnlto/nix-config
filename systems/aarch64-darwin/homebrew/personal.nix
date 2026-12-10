_:

# rick (personal host) Homebrew. No shared-real-mac layer by design.
{
  homebrew = {
    brews = [
      "mas"
      "pre-commit"
      "herdr"
      "container"
      "mole"
    ];

    casks = [
      # Security & Password Management
      "1password"
      "1password-cli"
      "proton-pass"
      "proton-drive"
      "macpass"
      "ledger-wallet"

      # Productivity
      "raycast"
      "setapp"
      "obsidian"
      "marked-app"
      "caskhub"
      "granola"
      "drawio"
      "snapzy"
      "airstats"
      "dimble"

      # Communication & Collaboration
      "microsoft-teams"
      "microsoft-outlook"
      "whatsapp"
      "telegram"
      "signal"

      # Development & Terminal
      "orchard"
      "ghostty"
      "claude" # desktop
      "claude-code"
      "claude-devtools"

      # Browsers
      "google-chrome"
      "thebrowsercompany-dia"

      # Media & Entertainment
      "vlc"
      "betterdisplay"
      "spotify"
      "zwift"

      # Networking & Virtualization
      "tailscale-app"
      "protonvpn"
      "winbox"
      "orbstack"
    ];
  };
}
