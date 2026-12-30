#!/bin/sh
# Offline smoke test: runs the built binary against a throwaway HOME and checks
# the command surface that needs no network.
set -eu
cd "$(dirname "$0")/.."
BIN="$PWD/bin/nowifi"
[ -x "$BIN" ] || { echo "build first: make build" >&2; exit 1; }
TMP=$(mktemp -d "${TMPDIR:-/tmp}/nowifi-smoke.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
HOME="$TMP/home"; mkdir -p "$HOME"; export HOME

fail=0
check() { # name, expected-substring, command...
  name=$1; want=$2; shift 2
  out=$("$@" 2>&1 || true)
  case "$out" in
    *"$want"*) printf 'ok   %s\n' "$name" ;;
    *) printf 'FAIL %s: wanted [%s] in:\n%s\n' "$name" "$want" "$out"; fail=1 ;;
  esac
}

check "version"        "nowifi v0.1.0 (blood)"   "$BIN" --version
check "help"           "nowifi [command]"        "$BIN" --help
check "techniques"     "39. Upstream proxy"      "$BIN" techniques
check "wpa list"       "Smart common passwords"   "$BIN" techniques
check "config set"     "interface = en1"          "$BIN" config set interface en1
check "config get"     "en1"                     "$BIN" config get interface
check "config path"    "config.json"             "$BIN" config path
check "config unset"   "interface unset"         "$BIN" config unset interface
check "telemetry off"  "DISABLED (opt-in"        "$BIN" telemetry status
check "telemetry on"   "Telemetry enabled"       "$BIN" telemetry enable
check "telemetry off2" "Telemetry disabled"      "$BIN" telemetry disable
check "tools"          "External Tools"           "$BIN" tools
check "tools json"     '"name":"chisel"'          "$BIN" tools check --json
check "server info"    "18 techniques need NO server" "$BIN" server info
check "server flags"   "--upstream-proxy"         "$BIN" server flags
check "server list"    "No active servers"        "$BIN" server list
check "ecosystem"      "Complementary Tool Ecosystem" "$BIN" ecosystem
check "history"        "No sessions found"        "$BIN" history
check "history json"   "[]"                       "$BIN" history --json
check "reset"          "No leftover changes"      "$BIN" reset
check "privilege"      "Privileged helper"        "$BIN" privilege status
check "setup"          "nowifi setup"             "$BIN" setup
check "report"         "No pending"               "$BIN" report --list
check "server create"  "Created server entry"     "$BIN" server create -p cloudflare
check "server destroy" "Destroyed 1 server"       "$BIN" server destroy --all
check "portal list"    "No stored portal"         "$BIN" portal list
check "unknown cmd"    "unknown command"          "$BIN" frobnicate
check "preflight json" '"platform":"darwin"'      "$BIN" preflight --json

# PMKID offline audit: compute a capture with Python and let the binary find it.
if command -v python3 >/dev/null 2>&1; then
  mkdir -p "$HOME/.nowifi/captures"
  python3 - "$HOME/.nowifi/captures/resume.json" <<'PY'
import hashlib, hmac, json, sys
ssid, pw = b"CafeWiFi", b"changeme"
aa, spa = bytes.fromhex("aabbccddee01"), bytes.fromhex("112233445566")
pmk = hashlib.pbkdf2_hmac("sha1", pw, ssid, 4096, 32)
pmkid = hmac.new(pmk, b"PMK Name" + aa + spa, hashlib.sha1).digest()[:16].hex()
json.dump({"ssid": "CafeWiFi", "bssid": "aa:bb:cc:dd:ee:01", "client": "11:22:33:44:55:66", "pmkid": pmkid, "eapol": "", "source": "smoke"}, open(sys.argv[1], "w"))
PY
  check "crack resume" "RECOVERED PASSPHRASE: changeme" "$BIN" crack --resume -y
fi

if [ "$fail" -eq 0 ]; then echo "smoke: all checks passed"; else echo "smoke: FAILED"; exit 1; fi
