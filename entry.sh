#!/bin/sh
# Unified entrypoint — generic PaaS friendly.
#
# Generates the config at runtime (tmpfs / tmp, never baked into an image
# layer) and runs edge.core. The platform terminates TLS at its edge and
# forwards plain HTTP to the app, so the app itself never needs certificates.
#
# Environment:
#   UUID       (required)  VLESS client id — e.g. $(cat /proc/sys/kernel/random/uuid)
#   PORT       (default 8080)  the platform's port; most PaaS inject this
#   BIND       (default 0.0.0.0)  listen address (0.0.0.0 required on PaaS)
#   TRANSPORT  (default xhttp)  ws | xhttp   (xhttp is the shape-correct default)
#   PATH_URI   (default /assets/app-8f21.js)  the secret request path
#   LOGLEVEL   (default warning)
#   CONF_DIR   (auto)  where the runtime config is written
set -eu

PORT="${PORT:-8080}"
BIND="${BIND:-0.0.0.0}"
TRANSPORT="${TRANSPORT:-xhttp}"
PATH_URI="${PATH_URI:-/assets/app-8f21.js}"
LOGLEVEL="${LOGLEVEL:-warning}"
UUID="${UUID:?UUID is required, e.g. -e UUID=\$(cat /proc/sys/kernel/random/uuid)}"

# Config location: prefer tmpfs, fall back to TMPDIR/tmp so it also works on
# minimal PaaS images without /dev/shm or with a read-only root filesystem.
if [ -z "${CONF_DIR:-}" ]; then
	if [ -d /dev/shm ] && [ -w /dev/shm ]; then
		CONF_DIR=/dev/shm
	else
		CONF_DIR="${TMPDIR:-/tmp}"
	fi
fi
mkdir -p "$CONF_DIR"
CONF="$CONF_DIR/edge.json"

case "$TRANSPORT" in
	xhttp|splithttp)
		STREAM='"network":"splithttp","splithttpSettings":{"host":"","path":"'"$PATH_URI"'","mode":"auto","xPaddingBytes":"100-1000"}' ;;
	*)
		STREAM='"network":"ws","wsSettings":{"host":"","path":"'"$PATH_URI"'"}' ;;
esac

cat > "$CONF" <<EOF
{
  "log": {"loglevel": "$LOGLEVEL", "access": "none"},
  "inbounds": [{
    "tag": "in",
    "listen": "$BIND",
    "port": $PORT,
    "protocol": "vless",
    "settings": {"clients": [{"id": "$UUID"}], "decryption": "none"},
    "streamSettings": {$STREAM}
  }],
  "outbounds": [{"tag": "out", "protocol": "freedom", "settings": {}}]
}
EOF

echo "edge: transport=$TRANSPORT bind=$BIND port=$PORT path=$PATH_URI"
exec /srv/edge run -c "$CONF"
