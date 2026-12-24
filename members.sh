# List the members of a ZeroTier network
set -euo pipefail

config="$HOME/.ztstatus-token"
[[ -r $config ]] || { print -u2 "Missing $config"; exit 1; }

# Read key=value lines without executing the file
setting() {
  sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$config" | head -n 1 | tr -d "\"' \r"
}

api=$(setting api)
cloudnet=$(setting cloudnet)
[[ -n $api && -n $cloudnet ]] || { print -u2 "Add api=... and cloudnet=... to $config"; exit 1; }

curl -fsSL \
  -H "Authorization: token ${api}" \
  "https://api.zerotier.com/api/v1/network/${cloudnet}/member" \
| python3 -c '
import sys, json, time

members = json.load(sys.stdin)
now_ms = time.time() * 1000.0
rows = [("NAME", "AUTHORIZED", "SECONDS_AGO", "IPS")]

for m in members:
    cfg = m.get("config") or {}
    name = m.get("name") or "-"
    auth = "yes" if cfg.get("authorized") else "no"
    last_ms = m.get("lastSeen") or m.get("lastOnline") or 0
    secs = str(max(0, int((now_ms - last_ms) / 1000))) if last_ms > 0 else "never"
    ips = ",".join(cfg.get("ipAssignments") or []) or "-"
    rows.append((name, auth, secs, ips))

widths = [max(len(r[i]) for r in rows) for i in range(len(rows[0]))]
for idx, r in enumerate(rows):
    print("  ".join(v.ljust(widths[i]) for i, v in enumerate(r)))
    if idx == 0:
        print("  ".join("-" * w for w in widths))
'
