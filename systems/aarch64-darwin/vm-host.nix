{
  lib,
  pkgs,
  username,
  ...
}:

# Host-side VM tooling for rick (NOT the morty guest). Imported only in rick's
# extraModules so it never lands inside the VM.
#   - tart + packer (nixpkgs; cirruslabs brew tart formula is broken, packer BUSL)
#   - launchd agents that keep the morty VM + its SOCKS tunnel up, gated on a
#     sentinel file so corp access is opt-in (off = no Zscaler VM burning cycles).
let
  # launchd watches this path; the agents run only while it exists. `morty up`
  # touches it, `morty down` removes it. Absent by default -> VM stays off across
  # reboots until corp access is wanted.
  flag = "/Users/${username}/.config/corp/morty-enabled";
  keepAliveWhileEnabled = {
    PathState.${flag} = true;
  };

  # Untracked file of corp hosts, one `host[:port]` per line (port defaults to
  # 443; `#` comments allowed). The tunnel forwards each to the same loopback
  # port (resolved at morty, so ZPA DNS applies) and /etc/hosts pins the names
  # to 127.0.0.1. :443 is privileged, so it lands on :8443 and a root socat
  # relays loopback :443 -> :8443, so only the first :443 host is used; later
  # ones are dropped with a warning instead of failing the tunnel. Every client (CLIs,
  # WebSockets) then reaches them with no proxy settings; TLS stays end-to-end
  # because the hostname and SNI are unchanged.
  forwardHosts = "/Users/${username}/.config/corp/forward-hosts";
  readForwardHosts = ''grep -v '^[[:space:]]*#' "${forwardHosts}" 2>/dev/null | tr -d ' \t' | sed '/^$/d' | awk -F: '{ p = (NF > 1 ? $2 : 443) } p == 443 && seen++ { print "forward-hosts: skipping extra :443 host " $1 > "/dev/stderr"; next } 1' '';

  # Resolves morty's current IP and holds open a SOCKS proxy on :1080. Waits for
  # the VM to boot + sshd to accept before launching ssh, so a transient empty IP
  # or not-yet-ready sshd during boot doesn't wedge the agent (KeepAlive revives
  # on genuine tunnel drops; this loop covers the boot race).
  mortySocks = pkgs.writeShellScript "morty-socks" ''
    ip=""
    for _ in $(seq 1 30); do
      ip=$(${pkgs.tart}/bin/tart ip morty 2>/dev/null)
      if [ -n "$ip" ] && (exec 3<>/dev/tcp/"$ip"/22) 2>/dev/null; then
        exec 3>&- 3<&-
        break
      fi
      ip=""
      sleep 2
    done
    [ -n "$ip" ] || { echo "morty not reachable after 60s" >&2; exit 1; }
    fwd=()
    while read -r entry; do
      host=''${entry%%:*}
      port=443
      [ "$host" = "$entry" ] || port=''${entry##*:}
      local=$port
      [ "$port" = 443 ] && local=8443
      fwd+=(-L "127.0.0.1:$local:$host:$port")
    done < <(${readForwardHosts})
    exec /usr/bin/ssh -N -D 127.0.0.1:1080 "''${fwd[@]}" \
      -i "$HOME/.ssh/morty_operator" \
      -o IdentitiesOnly=yes -o HostKeyAlias=morty \
      -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$HOME/.config/corp/morty_known_hosts" \
      -o ServerAliveInterval=20 -o ServerAliveCountMax=3 -o ExitOnForwardFailure=yes \
      admin@"$ip"
  '';
  # Serves the untracked corp PAC over http on 127.0.0.1:8099 with the correct
  # MIME (macOS honors an http:// system PAC; a file:// PAC is silently ignored).
  # The system auto-proxy URL points here (set once via networksetup).
  pacServer = pkgs.writeText "corp-pac-server.py" ''
    import http.server, os
    PAC = os.path.expanduser("~/.config/corp/corp.pac")
    class H(http.server.BaseHTTPRequestHandler):
        def do_GET(s):
            try:
                b = open(PAC, "rb").read()
            except OSError:
                s.send_error(503); return
            s.send_response(200)
            s.send_header("Content-Type", "application/x-ns-proxy-autoconfig")
            s.send_header("Content-Length", str(len(b)))
            s.end_headers()
            try:
                s.wfile.write(b)
            except (BrokenPipeError, ConnectionResetError):
                pass
        def log_message(s, *a): pass
    # Threaded: every app on the host resolves this PAC, so requests arrive
    # concurrently; a single-threaded server head-of-line-blocks on one slow
    # client and wedges every other PAC fetch.
    srv = http.server.ThreadingHTTPServer(("127.0.0.1", 8099), H)
    srv.daemon_threads = True
    srv.serve_forever()
  '';

  # On/off switch for the whole corp stack. `up` flips the sentinel and launchd
  # starts VM + tunnel + PAC; `down` removes it and stops them.
  mortyCtl = pkgs.writeShellScriptBin "morty" ''
    flag="$HOME/.config/corp/morty-enabled"
    case "''${1:-}" in
      up)
        mkdir -p "$(dirname "$flag")" && touch "$flag"
        echo "morty enabled -- launchd bringing up VM + SOCKS :1080 + PAC"
        ;;
      down)
        rm -f "$flag"
        # PathState only gates restarts; launchd never stops a running job itself.
        ${pkgs.tart}/bin/tart stop morty 2>/dev/null || true
        for job in morty-socks morty-pac; do
          launchctl kill SIGTERM "gui/$(id -u)/org.nixos.$job" 2>/dev/null || true
        done
        echo "morty disabled -- VM, tunnel and PAC stopped"
        ;;
      status)
        if [ -e "$flag" ]; then echo "flag: enabled"; else echo "flag: disabled"; fi
        ${pkgs.tart}/bin/tart list 2>/dev/null | grep -E 'NAME|morty' || true
        ;;
      *)
        echo "usage: morty up|down|status" >&2
        exit 2
        ;;
    esac
  '';
in
{
  environment.systemPackages = [
    pkgs.tart
    pkgs.packer
    pkgs.vault
    mortyCtl
  ];

  # nix-darwin no longer manages /etc/hosts, and Docker edits it too, so own
  # only a marked block.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    begin="# BEGIN corp-forward (nix-darwin)"
    end="# END corp-forward (nix-darwin)"
    tmp=$(mktemp)
    sed "/^$begin\$/,/^$end\$/d" /etc/hosts > "$tmp"
    hosts=$(${readForwardHosts} | cut -d: -f1 | sort -u | sed 's/^/127.0.0.1 /')
    if [ -n "$hosts" ]; then
      printf '%s\n%s\n%s\n' "$begin" "$hosts" "$end" >> "$tmp"
    fi
    if ! cmp -s "$tmp" /etc/hosts; then
      echo "updating corp-forward block in /etc/hosts" >&2
      cat "$tmp" > /etc/hosts
      dscacheutil -flushcache
      killall -HUP mDNSResponder || true
    fi
    rm -f "$tmp"
  '';

  # Unprivileged processes can bind :443 only on 0.0.0.0 (LAN-exposed), so a
  # root relay owns loopback :443 and drops to nobody after binding.
  launchd.daemons.corp-https-forward.serviceConfig = {
    ProgramArguments = [
      "${pkgs.socat}/bin/socat"
      "TCP-LISTEN:443,bind=127.0.0.1,reuseaddr,fork,su=nobody"
      "TCP:127.0.0.1:8443"
    ];
    RunAtLoad = false;
    KeepAlive = keepAliveWhileEnabled;
    ThrottleInterval = 10;
    StandardOutPath = "/var/log/corp-https-forward.log";
    StandardErrorPath = "/var/log/corp-https-forward.log";
  };

  launchd.user.agents = {
    # Run the morty VM (graphics on, so clipboard + ZCC reauth work) only while
    # the sentinel exists; `morty down` removes it and launchd SIGTERMs `tart run`.
    morty-vm.serviceConfig = {
      ProgramArguments = [
        "${pkgs.tart}/bin/tart"
        "run"
        "morty"
      ];
      RunAtLoad = false;
      KeepAlive = keepAliveWhileEnabled;
      ThrottleInterval = 10;
      StandardOutPath = "/tmp/morty-vm.log";
      StandardErrorPath = "/tmp/morty-vm.log";
    };

    # Keep the SOCKS tunnel (rick :1080 -> morty) up for the corp browser / CLI.
    morty-socks.serviceConfig = {
      ProgramArguments = [ "${mortySocks}" ];
      RunAtLoad = false;
      KeepAlive = keepAliveWhileEnabled;
      ThrottleInterval = 10;
      StandardOutPath = "/tmp/morty-socks.log";
      StandardErrorPath = "/tmp/morty-socks.log";
    };

    # Serve the corp PAC over http (the system auto-proxy URL points here) so any
    # browser routes corp domains through the tunnel; everything else DIRECT.
    morty-pac.serviceConfig = {
      ProgramArguments = [
        "${pkgs.python3}/bin/python3"
        "${pacServer}"
      ];
      RunAtLoad = false;
      KeepAlive = keepAliveWhileEnabled;
      ThrottleInterval = 10;
      StandardOutPath = "/tmp/morty-pac.log";
      StandardErrorPath = "/tmp/morty-pac.log";
    };
  };
}
