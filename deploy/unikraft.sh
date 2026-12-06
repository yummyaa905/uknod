#!/usr/bin/env bash
# Deploy the B variant to Unikraft Cloud, behind Cloudflare.
#
#   UUID=$(cat /proc/sys/kernel/random/uuid) HOST=cdn.example.com bash B/deploy.sh
#
# TLS is terminated by the platform edge and forwarded as plain HTTP to the app,
# so the app never needs certs. Cloudflare proxies the platform domain.
set -euo pipefail

IMG="${IMG:-edge:b}"
NAME="${NAME:-edge}"
METRO="${METRO:-fra}"
MEM="${MEM:-512M}"
UUID="${UUID:?set UUID=\$(cat /proc/sys/kernel/random/uuid)}"
HOST="${HOST:?set HOST=your.cloudflare.hostname}"
TRANSPORT="${TRANSPORT:-xhttp}"

if unikraft instance get "$NAME" >/dev/null 2>&1; then
	echo "instance '$NAME' exists -> deleting for a clean recreate"
	unikraft instance delete "$NAME" --force
fi

# Main path: latest tag + per-instance env only (image pull is idempotent).
unikraft run \
	--metro "$METRO" \
	--name "$NAME" \
	--memory "$MEM" \
	--publish 443:8080/http+tls \
	--scale-to-zero "policy=on,cooldown-time=1000" \
	--env UUID="$UUID" \
	--env TRANSPORT="$TRANSPORT" \
	"$IMG"

echo
echo "platform domain:"
unikraft instance get "$NAME"
echo
echo "Cloudflare:"
echo "  1. add a proxied (orange) dummy where '$HOST' is:"
echo "     CNAME -> the platform domain above"
echo "  2. SSL/TLS mode = Full. Full(strict) only if you terminate TLS in-app,"
echo "     otherwise the platform's own cert fails the check."
