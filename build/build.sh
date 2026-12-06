#!/usr/bin/env bash
# Build edge.core: re-module -> camouflage -> compile -> de-brand -> report.
#
#   MOD=gitlab.com/orph/edge-core bash build/build.sh
#
# Requires: go toolchain, python3.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ="$(cd "$HERE/.." && pwd)"
SRC="$PROJ/src"
WORK="$PROJ/work/src"
OUTDIR="$PROJ/bin"
BIN="$OUTDIR/edge.core"
UPSTREAM_MOD="github.com/xtls/xray-core"
MOD="${MOD:-gitlab.com/orph/edge-core}"

[ -d "$SRC" ] || { echo "src/ missing — run: make fetch"; exit 1; }

echo "== 0. copy source"
rm -rf "$WORK"
mkdir -p "$WORK" "$OUTDIR"
cp -a "$SRC/." "$WORK/"
rm -rf "$WORK/.git"

echo "== 1. re-module ($UPSTREAM_MOD -> $MOD)"
# -Z + xargs -0: safe with spaces / zero matches
grep -rlZ --include='*.go' --include='go.mod' -- "$UPSTREAM_MOD" "$WORK" 2>/dev/null \
	| xargs -0 -r sed -i "s|$UPSTREAM_MOD|$MOD|g"

echo "== 2. camouflage patch (health probes 404 -> 200)"
python3 "$HERE/camouflage.py" "$WORK"

if [ "${SKIP_BUILD:-0}" = "1" ]; then
	echo "== 3. compile: SKIPPED (SKIP_BUILD=1) -> tree ready at $WORK"
	echo "   (source stages validated; run without SKIP_BUILD on a host with go)"
	exit 0
fi

echo "== 3. compile"
command -v go >/dev/null || { echo "go toolchain not found in PATH"; exit 1; }
( cd "$WORK" && CGO_ENABLED=0 go build -trimpath -buildvcs=false -ldflags "-s -w" -o "$BIN.tmp" ./main )

echo "== 4. de-brand (equal-length byte swap)"
python3 "$HERE/patchstrings.py" "$BIN.tmp" "$BIN"
rm -f "$BIN.tmp"

echo "== 5. report"
ls -l "$BIN"
echo "next: make verify   # fingerprint gate"
