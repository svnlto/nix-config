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
  # 443; `#` comments allowed). /etc/resolver sends each name to the gateway's
  # DNS, which answers with gatewayAddress; the gateway relays every listed
  # port there through the SOCKS tunnel, so names resolve and egress at morty
  # (ZPA applies). gatewayAddress is a lo0 alias rather than loopback so VMs on
  # this Mac (the Apple container machine) reach it over their default route
  # and get the same names with no config inside the guest. A port with one
  # host is a plain TCP relay (SSH works); a port with several routes by TLS
  # SNI. TLS stays end-to-end because the hostname and SNI are unchanged.
  forwardHosts = "/Users/${username}/.config/corp/forward-hosts";
  readForwardHosts = ''grep -v '^[[:space:]]*#' "${forwardHosts}" 2>/dev/null | tr -d ' \t' | sed '/^$/d' '';
  # RFC 2544 benchmarking range: never routed, so it can't shadow corp, ZPA or Docker ranges.
  gatewayAddress = "198.18.0.1";
  gatewayDnsPort = "15353";
  resolverMarker = "# corp-gateway (nix-darwin)";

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
    # Compression off: the payload is TLS, so zlib only burns CPU and caps the hop near 300 Mbit/s.
    exec /usr/bin/ssh -N -D 127.0.0.1:1080 -o Compression=no \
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

  # DNS for the forward-hosts names plus a TCP relay per listed port, both on
  # gatewayAddress, egressing through the SOCKS tunnel. Runs as root to bind
  # privileged ports on the alias, then drops to nobody.
  corpGateway = pkgs.writeText "corp-gateway.py" ''
    import asyncio, ipaddress, logging, os, pwd, socket, struct, subprocess, sys, time
    from collections import defaultdict

    HOSTS_FILE, ADDRESS, DNS_PORT = sys.argv[1], sys.argv[2], int(sys.argv[3])
    SOCKS = ("127.0.0.1", 1080)
    CONNECT_TIMEOUT = 30
    TAILNET = ipaddress.ip_network("100.64.0.0/10")
    TAILNET_PORT = 443

    def load(path):
        routes = defaultdict(set)
        with open(path) as f:
            for line in f:
                entry = line.split("#", 1)[0].strip().lower()
                if entry:
                    host, _, port = entry.partition(":")
                    routes[int(port or 443)].add(host)
        return routes

    ROUTES = load(HOSTS_FILE)
    NAMES = set().union(*ROUTES.values())

    def covered(name, names):
        return any(name == n or name.endswith("." + n) for n in names)

    # Root logger, so asyncio's own errors (failed accepts) get a timestamp too.
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(message)s", stream=sys.stdout)
    log = logging.info

    def tailnet_ip():
        iface = None
        for line in subprocess.run(["/sbin/ifconfig"], capture_output=True, text=True).stdout.splitlines():
            if not line[:1].isspace():
                iface = line.split(":", 1)[0]
            # utun only: carrier-grade NAT Wi-Fi also hands out 100.64.0.0/10, and that must never get a listener
            elif iface.startswith("utun") and line.split()[:1] == ["inet"]:
                if ipaddress.ip_address(line.split()[1]) in TAILNET:
                    return line.split()[1]
        return None

    def dns_answer(q, address):
        p, labels = 12, []
        while q[p]:
            labels.append(q[p + 1:p + 1 + q[p]].decode())
            p += 1 + q[p]
        qtype = struct.unpack(">H", q[p + 1:p + 3])[0]
        question = q[12:p + 5]
        if not covered(".".join(labels).lower(), NAMES):
            return q[:2] + struct.pack(">HHHHH", 0x8183, 1, 0, 0, 0) + question
        if qtype != 1:
            return q[:2] + struct.pack(">HHHHH", 0x8180, 1, 0, 0, 0) + question
        record = struct.pack(">HHHIH", 0xC00C, 1, 1, 30, 4) + socket.inet_aton(address)
        return q[:2] + struct.pack(">HHHHH", 0x8180, 1, 1, 0, 0) + question + record

    class Dns(asyncio.DatagramProtocol):
        def __init__(self, address):
            self.address = address

        def connection_made(self, transport):
            self.transport = transport

        def datagram_received(self, q, addr):
            try:
                self.transport.sendto(dns_answer(q, self.address), addr)
            except (IndexError, struct.error, UnicodeDecodeError):
                pass

    def sni(hello):
        p = 5 + 4 + 2 + 32
        p += 1 + hello[p]
        p += 2 + struct.unpack(">H", hello[p:p + 2])[0]
        p += 1 + hello[p]
        end = p + 2 + struct.unpack(">H", hello[p:p + 2])[0]
        p += 2
        while p + 4 <= end:
            kind, size = struct.unpack(">HH", hello[p:p + 4])
            p += 4
            if kind == 0:
                n = struct.unpack(">H", hello[p + 3:p + 5])[0]
                return hello[p + 5:p + 5 + n].decode().lower()
            p += size
        return None

    async def socks_connect(host, port):
        r, w = await asyncio.open_connection(*SOCKS)
        try:
            w.write(b"\x05\x01\x00")
            await r.readexactly(2)
            name = host.encode()
            w.write(b"\x05\x01\x00\x03" + bytes([len(name)]) + name + struct.pack(">H", port))
            reply = await r.readexactly(4)
            if reply[1] != 0:
                raise ConnectionError(f"SOCKS refused {host}:{port} (code {reply[1]})")
            size = {1: 4, 4: 16}.get(reply[3]) or (await r.readexactly(1))[0]
            await r.readexactly(size + 2)
        # BaseException: the connect timeout cancels this coroutine, and the socket must not outlive it
        except BaseException:
            w.close()
            raise
        return r, w

    async def pipe(r, w):
        try:
            while data := await r.read(65536):
                w.write(data)
                await w.drain()
            # half-close: a full close here drops the reply or upload still in flight the other way
            try:
                w.write_eof()
            except OSError:
                w.close()
        except ConnectionError:
            w.close()

    def relay(port, targets):
        async def handle(cr, cw):
            peer = cw.get_extra_info("peername")[0]
            try:
                first = b""
                if len(targets) == 1:
                    host = next(iter(targets))
                else:
                    header = await asyncio.wait_for(cr.readexactly(5), 10)
                    first = header + await cr.readexactly(struct.unpack(">H", header[3:5])[0])
                    host = sni(first)
                    if not host or not covered(host, targets):
                        raise ConnectionError(f"no route for SNI {host!r} on :{port}")
                start = time.monotonic()
                try:
                    sr, sw = await asyncio.wait_for(socks_connect(host, port), CONNECT_TIMEOUT)
                except asyncio.TimeoutError:
                    raise ConnectionError(f"SOCKS connect to {host}:{port} timed out after {CONNECT_TIMEOUT}s") from None
                log(f"{peer} -> {host}:{port} in {time.monotonic() - start:.1f}s")
                sw.write(first)
                try:
                    await asyncio.gather(pipe(cr, sw), pipe(sr, cw))
                finally:
                    sw.close()
                    cw.close()
            except (OSError, asyncio.IncompleteReadError, asyncio.TimeoutError, IndexError, struct.error) as e:
                log(f"{peer} :{port} failed: {e}")
                cw.close()
        return handle

    async def watch_tailnet(bound):
        while True:
            await asyncio.sleep(30)
            if (now := tailnet_ip()) != bound:
                # binds below 1024 need root, which is gone: exit so launchd restarts on the new address
                raise SystemExit(f"tailnet address {bound} -> {now}, restarting")

    async def main():
        loop = asyncio.get_running_loop()
        servers = [await asyncio.start_server(relay(port, targets), ADDRESS, port) for port, targets in ROUTES.items()]
        await loop.create_datagram_endpoint(lambda: Dns(ADDRESS), local_addr=("127.0.0.1", DNS_PORT))
        # Phone over Tailscale: split DNS points at rick's tailnet IP, answered with that IP, HTTPS relayed on it.
        tailnet = tailnet_ip()
        if tailnet and TAILNET_PORT in ROUTES:
            servers.append(await asyncio.start_server(relay(TAILNET_PORT, ROUTES[TAILNET_PORT]), tailnet, TAILNET_PORT))
            tailnet_dns = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            # InternetSharing (tart's NAT DNS proxy) holds *:53; SO_REUSEADDR lets this more specific bind coexist.
            tailnet_dns.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            tailnet_dns.bind((tailnet, 53))
            await loop.create_datagram_endpoint(lambda: Dns(tailnet), sock=tailnet_dns)
        if os.getuid() == 0:
            nobody = pwd.getpwnam("nobody")
            os.setgid(nobody.pw_gid)
            os.setuid(nobody.pw_uid)
        log(f"gateway on {ADDRESS} ports {sorted(ROUTES)}, DNS 127.0.0.1:{DNS_PORT}, tailnet {tailnet or 'down'} for {sorted(NAMES)}")
        await asyncio.gather(*(s.serve_forever() for s in servers), asyncio.Event().wait(), watch_tailnet(tailnet))

    asyncio.run(main())
  '';

  # On/off switch for the whole corp stack. `up` flips the sentinel and launchd
  # starts VM + tunnel + PAC; `down` removes it and stops them.
  mortyCtl = pkgs.writeShellScriptBin "morty" ''
    flag="$HOME/.config/corp/morty-enabled"
    case "''${1:-}" in
      up)
        mkdir -p "$(dirname "$flag")" && touch "$flag"
        echo "morty enabled -- launchd bringing up VM + SOCKS :1080 + PAC + gateway ${gatewayAddress}"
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

  # `container machine run` boots a stopped machine, so without this check any
  # client that reconnects on its own (herdr) restarts devbox after a stop.
  devboxProxy = pkgs.writeShellScript "devbox-proxy" ''
    container=/opt/homebrew/bin/container
    if ! "$container" machine inspect devbox 2>/dev/null \
      | ${pkgs.jq}/bin/jq -e '.[0].status == "running"' >/dev/null; then
      echo "devbox is stopped; start it with: just devbox-start" >&2
      exit 1
    fi
    exec "$container" machine run --root -i -n devbox -- /usr/sbin/sshd -i
  '';
in
{
  environment.systemPackages = [
    pkgs.tart
    pkgs.packer
    pkgs.vault
    mortyCtl
  ];

  # One /etc/resolver file per forward-hosts name (the file name is the domain
  # it answers for), marked so stale ones are found and removed.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    # Removes the /etc/hosts pins the loopback forwards used before the gateway.
    if grep -q '^# BEGIN corp-forward (nix-darwin)$' /etc/hosts; then
      tmp=$(mktemp)
      sed '/^# BEGIN corp-forward (nix-darwin)$/,/^# END corp-forward (nix-darwin)$/d' /etc/hosts > "$tmp"
      cat "$tmp" > /etc/hosts
      rm -f "$tmp"
    fi
    mkdir -p /etc/resolver
    for f in /etc/resolver/*; do
      grep -qx '${resolverMarker}' "$f" 2>/dev/null && rm -f "$f"
    done
    for host in $(${readForwardHosts} | cut -d: -f1 | sort -u); do
      printf '%s\nnameserver 127.0.0.1\nport ${gatewayDnsPort}\n' '${resolverMarker}' > "/etc/resolver/$host"
    done
    dscacheutil -flushcache
    killall -HUP mDNSResponder || true
  '';

  launchd.daemons.corp-gateway.serviceConfig = {
    ProgramArguments = [
      "/bin/sh"
      "-c"
      "/sbin/ifconfig lo0 alias ${gatewayAddress}/32; exec ${pkgs.python3}/bin/python3 ${corpGateway} ${forwardHosts} ${gatewayAddress} ${gatewayDnsPort}"
    ];
    RunAtLoad = false;
    KeepAlive = keepAliveWhileEnabled;
    ThrottleInterval = 10;
    StandardOutPath = "/var/log/corp-gateway.log";
    StandardErrorPath = "/var/log/corp-gateway.log";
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

  # devbox (Apple container machine, `just devbox-up`): sshd runs per connection
  # inside the box, so nothing listens and the machine IP never matters. The
  # proxy only connects to a running box (see devboxProxy).
  home-manager.users.${username}.home.file.".ssh/config.d/devbox".text = ''
    Host devbox
      User ${username}
      ProxyCommand ${devboxProxy}
      IdentityFile ~/.ssh/devbox_operator
      IdentitiesOnly yes
      ForwardAgent yes
      HostKeyAlias devbox
      UserKnownHostsFile ~/.config/devbox/known_hosts
      StrictHostKeyChecking yes
  '';
}
