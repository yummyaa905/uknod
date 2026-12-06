#!/usr/bin/env bash
# Build the image from the root Dockerfile and run it locally.
# Works on any machine with Docker; good for smoke-testing before a PaaS push.
#
#   UUID=$(cat /proc/sys/kernel/random/uuid) bash deploy/local.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PORT="${PORT:-8080}"
TRANSPORT="${TRANSPORT:-xhttp}"
UUID="${UUID:-$(cat /proc/sys/kernel/random/uuid)}"

echo "[i] UUID=$UUID  transport=$TRANSPORT  port=$PORT"
docker build -t edge:local "$ROOT"
exec docker run --rm -it \
	-p "${PORT}:${PORT}" \
	-e PORT="$PORT" \
	-e BIND=0.0.0.0 \
	-e TRANSPORT="$TRANSPORT" \
	-e UUID="$UUID" \
	edge:local
