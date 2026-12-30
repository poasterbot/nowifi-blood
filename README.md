# nowifi (Blood) — dependencyless captive-portal bypass & Wi-Fi security tool

A single-file, **dependencyless** clone of [nowifi](https://github.com/MikkoParkkola/nowifi)
written in [Blood](https://github.com/anomalyco/blood) (0.0.28), shipped as one
**macOS arm64** binary. No Go runtime, no Homebrew packages, no external tunnel
binaries, no scripts — just `nowifi`.

> Based on nowifi by Mikko Parkkola (https://github.com/MikkoParkkola/nowifi).
> This is a clean-room Blood implementation of the same command surface and
> behaviour; upstream's Go code was the specification.

```
$ nowifi --version
nowifi v0.1.0 (blood) — Based on nowifi by Mikko Parkkola (https://github.com/MikkoParkkola/nowifi)
$ otool -L nowifi
nowifi:
	/usr/lib/libSystem.B.dylib
```

## Install

```sh
curl -fsSL https://github.com/poasterbot/nowifi-blood/releases/latest/download/nowifi-macos-arm64 -o nowifi
chmod +x nowifi
xattr -d com.apple.quarantine nowifi 2>/dev/null || true
./nowifi --version
```

The release also ships `SHA256SUMS`. Verify with `shasum -a 256 -c SHA256SUMS`.

Or build from source (needs Blood 0.0.28 and Xcode Command Line Tools):

```sh
blood build nowifi.main -o bin/nowifi     # or: make build
```

## What it does

Same commands and flags as upstream nowifi v0.18.1:

| Area | Commands |
|---|---|
| Assess | `diagnose` (`-f json\|markdown`, `-o FILE`, `--fast`), `scan [--json]`, `score [--json]`, `forensics [--json] [-f both\|json\|txt] [-o DIR] [--baseline] [--baseline-file FILE]`, `recon [--json]` |
| Connect | `nowifi` (root session), `status`, `watch`, `portal login\|list\|forget`, `reset`, `crack` |
| Set up | `config list\|get\|set\|unset\|path`, `doctor`, `preflight`, `techniques`, `tools`, `server`, `setup [--wizard]`, `update`, `privilege`, `telemetry enable\|disable\|status` |
| Other | `ui [--port]`, `menubar`, `ecosystem`, `history`, `report` |

Run `nowifi help` for the full flag list, or `nowifi techniques` for the 47
techniques (39 portal + 4 WPA + 4 smart-cracking).

### Core behaviour (all pure Blood, no external tools)

- **Connectivity detection** — the same four canaries (Apple CNA, Google 204,
  Firefox, Microsoft NCSI) with the same consensus rule: a cross-domain redirect
  is an instant captive verdict, a majority failure is a transparent/firewall
  portal, and an all-domains-one-IP DNS answer is a hijack. Plus 19 portal
  vendor signatures (URL/HTML/header scoring), auth-method hints and inflight
  DNS hints.
- **Probes** — external DNS (1.1.1.1/8.8.8.8/9.9.9.9 with real A queries),
  ICMP, IPv6 leak, HTTPS, 22 whitelisted destinations, 26 egress TCP ports,
  QUIC (UDP/443), NTP (UDP/123), DoH (Cloudflare/Google).
- **Captive-resistant internet check** — quorum of 3: TLS to 1.1.1.1, TLS to
  9.9.9.9, random-token HTTPS 204 from Google; 2 of 3 required (rejects
  single-whitelist captive networks).
- **Bypass engine** — runs serverless techniques in upstream order, asks before
  active ones (unless `--approve-all`), verifies success with the quorum check,
  and restores everything on exit.

| # | Technique | In this build |
|---|---|---|
| 1 | IPv6 bypass | finding from the IPv6 probe |
| 2 | HTTPS/WS tunnel | real when `--tunnel-server http://host:port` is an HTTP CONNECT proxy (sets system web+HTTPS proxy); otherwise reports "needs server" |
| 3 | CNA User-Agent spoof | real (Apple CNA, iOS CNA, Wispr UAs + quorum verify) |
| 4 | JS-only bypass | real (httpbin / ifconfig.me / icanhazip) |
| 5 | HTTP CONNECT abuse | real (CONNECT through gateway :80/:8080/:3128) |
| 6–7 | MAC clone idle / any | real (ARP candidates, optional ping-based idle detection, DHCP renew, quorum verify, auto-restore) — opt-in |
| 11 | Whitelist domain abuse | finding from whitelist probes |
| 14 | MAC rotate | real (random locally-administered MAC, DHCP renew, verify, restore on failure) |
| 15 | DHCP rotate | real (lease renew + verify) |
| 17 | CF Workers proxy | checks configured `--cf-workers` URL or Cloudflare reachability (finding) |
| 19 | DoH tunnel | finding from the DoH probe |
| 20 | CAPPORT extend | real (RFC 8908 API from DHCP option 114; `can-extend-session`) |
| 21 | DoQ tunnel | real UDP/853 DoQ probe (default `dns.adguard.com`, `--doq-server`) |
| 23 | DHCP Option 121 route | real (`route add` for advertised non-default routes, quorum verify, journaled) |
| 26 | Alt interface | finding (non-Wi-Fi interface with IPv4) |
| 29 | H2 CONNECT | real when `--h2-proxy http://host:port` (same CONNECT proxy path) |
| 36 | Auto portal completion | real heuristic: free terms/accept forms only; stops at password, payment or CAPTCHA |
| 39 | Upstream proxy chaining | real: verifies CONNECT, points macOS web + HTTPS proxies at the proxy (restored on exit) |

Techniques that need a server or a third-party tunnel binary (chisel, iodine,
hans, hysteria, cloudflared, ntpescape, WireGuard, SSH, QUIC/HTTP3, MASQUE,
WebTransport, gRPC, SSE, CONNECT-IP, WARP, TURN, ECH, session-cookie replay,
portal default creds, additive roaming share) are listed, ordered and probed for
feasibility, and report plainly what they need when no endpoint is configured.
Finding-only techniques are reported as findings; only a verified traffic
carrier counts as success.

### Built-in tunnel endpoint (no external tools)

`nowifi server listen --addr 0.0.0.0:8080 --token SECRET` runs an authenticated
HTTP CONNECT proxy in Blood (also forwards absolute-URI `GET http://…`). Put it
on any host with a public address, then behind a portal:

```sh
sudo nowifi --upstream-proxy http://user:pass@your-host:8080
```

`nowifi` verifies the proxy accepts `CONNECT`, then sets the macOS web and
HTTPS proxies to it for the Wi-Fi service, verifies nothing else, and restores
the previous proxy state on exit (journaled in `~/.nowifi/restore.json`).

### Offline WPA audit (`nowifi crack`)

PMKID verification in pure Blood using `std.crypto` PBKDF2-HMAC-SHA1 and
HMAC-SHA1: `PMKID = HMAC-SHA1(PMK, "PMK Name" || AA || SPA)[:16]`. No hashcat,
aircrack-ng or GPU needed.

```sh
# ~/.nowifi/captures/resume.json (or any ~/.nowifi/captures/*.json):
# {"ssid":"CafeWiFi","bssid":"aa:bb:cc:dd:ee:01","client":"11:22:33:44:55:66",
#  "pmkid":"<32 hex>","eapol":"","source":"capture tool"}
nowifi crack --resume -y                 # wordlist + ~150 embedded common passwords
nowifi crack --resume -w rockyou.txt -y  # explicit wordlist
nowifi crack --scan-only                 # nearby networks
```

`--allow-active` is accepted (active deauth/WPS capture needs monitor mode and
is not performed by this build). Handshake (EAPOL) verification and capture
drivers are not implemented; PMKID captures crack offline.

### Web dashboard

`nowifi ui [--port 8787]` serves a single-page dashboard from a tiny HTTP/1.1
server in Blood: connection status, 39 techniques, scan, history, plus
`/api/status`, `/api/diagnose`, `/api/connect`, `/api/scan`, `/api/history`,
`/api/techniques`. No external assets. `nowifi menubar` starts the same server.

## Privacy

- **Telemetry** (`telemetry enable`) is opt-in and disabled by default. Events
  carry technique, success, provider, duration, version, os/arch. Never IP,
  MAC, SSID, portal URL or DNS names.
- **Heartbeat** — in this fork build the daily install-counter is **opt-in**
  (unlike upstream where it is default-on): it only fires when
  `NOWIFI_ENABLE_HEARTBEAT` is truthy, and `DO_NOT_TRACK` / `NO_TELEMETRY` /
  `NOWIFI_NO_TELEMETRY` force it off. State lives in `~/.nowifi/heartbeat/`.
- Everything is stored locally under `~/.nowifi/`: `config.json`,
  `telemetry.json`, `sessions.json`, `portal-credentials.json`,
  `servers.json`, `restore.json`, `captures/`, `pending-reports/`.
  Portal credentials are keyed by an FNV-1a fingerprint of SSID|BSSID|gateway
  (names are never stored) and passwords are never printed.

## Safety / what it changes

- Read-only commands (`status`, `diagnose`, `scan`, `score`, `forensics`,
  `recon`, `doctor`, `preflight`, `techniques`, `ecosystem`, `history`) change
  nothing.
- A root `nowifi` session journals the original MAC, proxy state and routes to
  `~/.nowifi/restore.json` (or `/var/run/nowifi/restore.json` as root) before
  changing anything. On exit, or with `sudo nowifi reset` after a crash, the
  journal is replayed: original MAC, DHCP renew, proxies off, routes deleted.
- `forensics` never uploads and never changes network state. `report` submits
  only with `--yes` via the `gh` CLI; `--dry-run` prints the body.
- `update` only checks GitHub; it never replaces the running binary.

## Build, test, layout

```sh
make check        # blood check
make test         # blood test (73 tests)
make build        # blood build nowifi.main -o bin/nowifi
make release      # dist/nowifi-macos-arm64 + dist/SHA256SUMS
make smoke        # run the built binary against a temp HOME
```

Blood 0.0.28 is pinned in `package.blood` (`toolchain`). Dependencies:
`http`, `tls.awslc`, `crypto.awslc` (AWS-LC statically linked by Blood; the
binary dynamically links only `libSystem`).

| File | Contents |
|---|---|
| `main.blood`, `cli.blood` | argv parsing, dispatch, help |
| `registry.blood` | 39 portal + 8 crack technique metadata |
| `wifi.blood` | macOS platform: networksetup/system_profiler/ifconfig/route/ipconfig/arp/scutil |
| `net.blood` | HTTP(S) client, DNS, TCP/UDP probes, ICMP |
| `detect.blood` | canaries, consensus, vendor/auth fingerprinting |
| `probe.blood` | leak enumeration, quorum internet check |
| `bypass.blood`, `guard.blood` | technique runners, approval, journal/restore |
| `score.blood`, `forensics.blood`, `crack.blood`, `server.blood`, `ui.blood`, `telemetry.blood`, `sessions.blood`, `diagmodel.blood` | scoring, forensic/recon capture, PMKID audit, CONNECT proxy, dashboard, telemetry/heartbeat, history, diagnose JSON |
| `cmd_info.blood`, `cmd_net.blood`, `config.blood`, `output.blood`, `util.blood` | command handlers and helpers |

## License

AGPL-3.0 (see `LICENSE`), with attribution to nowifi by Mikko Parkkola
(https://github.com/MikkoParkkola/nowifi).
