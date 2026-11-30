#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if ! command -v nginx >/dev/null 2>&1; then
    sudo apt-get update
    sudo apt-get install -y nginx
fi

curl -fsSL https://cdn.uptimerobot.com/api/IPv4.txt \
    -o "$TMP/ipv4.txt"

python3 - "$TMP" <<'PY'
import sys
from pathlib import Path
from ipaddress import IPv4Address

directory = Path(sys.argv[1])

ips = [
    str(IPv4Address(line.strip()))
    for line in (directory / "ipv4.txt").read_text().splitlines()
    if line.strip()
]

if not ips:
    raise SystemExit("Monitoring IP list is empty.")

rules = ["allow 127.0.0.1;"]
rules.extend(f"allow {ip};" for ip in ips)
rules.append("deny all;")

(directory / "allow.conf").write_text(
    "\n".join(rules) + "\n"
)

print(f"Validated {len(ips)} monitoring IP addresses.")
PY

sudo install -m 644 "$TMP/allow.conf" \
    /etc/nginx/uptimerobot-allow.conf

sudo install -m 644 "$DIR/nginx-health.conf" \
    /etc/nginx/sites-available/secure-ai-health

sudo rm -f /etc/nginx/sites-enabled/default

sudo ln -sfn /etc/nginx/sites-available/secure-ai-health \
    /etc/nginx/sites-enabled/secure-ai-health

sudo nginx -t
sudo systemctl enable nginx
sudo systemctl restart nginx

curl -fsS http://127.0.0.1/health

echo "Monitoring setup completed."
