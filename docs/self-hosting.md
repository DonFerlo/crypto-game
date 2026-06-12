# Self-hosting Duelverse on a Windows PC

Run the dedicated server + web page from a home PC instead of a VPS.
Fine for friends-and-family play; revisit a real VPS (roadmap Phase 2)
if uptime/latency starts to matter.

## How the client picks ws:// vs wss://

`Net.connect_to` chooses the scheme from the host you type in the ONLINE box:

| Host you enter | Scheme | Default port |
|---|---|---|
| `localhost`, any IP (`127.0.0.1`, `192.168.x.x`, public IP), `*.local` | `ws://` | 9050 |
| Any domain name (`duel.example.com`) | `wss://` | 443 |

So LAN/port-forward setups need no TLS, and tunnel/proxy setups need no
client configuration beyond typing the domain.

## 1. One-time PC setup

1. Install [Godot 4.6](https://godotengine.org/download/windows/) (standard
   build) and add it to PATH, e.g. `C:\Godot\godot.exe`.
2. Get the project onto the PC: `git clone <repo>` (or copy the folder).
3. Import once so caches exist: `godot --headless --import --path C:\duelverse`
4. Python 3 (from python.org or the Store) for the static web server.

## 2. Run the two servers

```bat
:: game server (WebSocket, port 9050)
godot --headless --path C:\duelverse -- --netserver

:: web page (port 8060) — serves build\web
python C:\duelverse\scripts\serve_web.py
```

Windows Firewall will prompt the first time — allow both on Private (LAN)
and, if port-forwarding, Public networks.

LAN play now works: other devices open `http://<pc-ip>:8060` and the ONLINE
box defaults to the right server automatically (page host + port 9050).

## 3. Reaching it from the internet

### Option A (recommended): Cloudflare Tunnel — no port forwarding, free TLS

Works behind CGNAT; nothing inbound is opened on your router.

1. Own a domain on Cloudflare (or move one there, free plan is fine).
2. Install [cloudflared](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/downloads/)
   on the PC and authenticate: `cloudflared tunnel login`
3. Create a tunnel and two public hostnames pointing at the local services
   (Dashboard → Zero Trust → Networks → Tunnels):
   - `play.yourdomain.com` → `http://localhost:8060`  (the game page)
   - `duel.yourdomain.com` → `http://localhost:9050`  (the WebSocket server)
4. Run it as a service so it survives reboots: `cloudflared service install`

Players open `https://play.yourdomain.com`, and in the ONLINE box type
`duel.yourdomain.com` (no port — wss/443 is automatic).

### Option B: router port forwarding (plain ws://)

1. Forward TCP **9050** and **8060** to the PC (set a static LAN IP first).
2. Use a dynamic-DNS name (e.g. DuckDNS) since home IPs change — but note:
   entering a DNS name makes the client use wss://, which this setup does
   not provide. With port forwarding, share your **raw public IP** instead
   (raw IPs use ws://), or put a TLS proxy (Caddy) in front.
3. Doesn't work behind CGNAT. Exposes open ports on your home network.

If in doubt, use Option A — it is easier *and* safer.

## 4. Keep it running

- Power settings: disable Sleep (Settings → System → Power).
- Auto-start on boot: Task Scheduler → Create Task → "Run whether user is
  logged on or not", trigger *At startup*, two actions (godot `--netserver`,
  python serve_web.py). Or drop a `.bat` with both lines into
  `shell:startup`.
- Windows Update reboots will kill live matches; set Active Hours to your
  play window.

## 5. Updating the game

```bat
cd C:\duelverse
git pull
godot --headless --import --path C:\duelverse
:: re-export the web build only if it isn't committed/copied from the Mac:
godot --headless --path C:\duelverse --export-release "Web" build\web\index.html
```

Restart the `--netserver` process after every update — client and server
must run the same code.

## Limitations (by design, for now)

- One match at a time per server process (Phase 1 scope).
- No rewind lag compensation — distant players notice peeker's advantage.
- HTTP page + ws on LAN is unencrypted; don't reuse it for real-money play.
