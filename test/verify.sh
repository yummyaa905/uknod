#!/usr/bin/env bash
# Fingerprint gate. Non-zero exit = do not ship.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ="$(cd "$HERE/.." && pwd)"
BIN="${1:-$PROJ/bin/edge.core}"
[ -f "$BIN" ] || { echo "no binary at $BIN (run: make build)"; exit 1; }
python3 "$PROJ/build/scan.py" "$BIN"
