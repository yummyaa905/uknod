#!/usr/bin/env bash
# Clone xray-core at the pinned commit into <proj>/src.
# Idempotent: re-running just verifies the commit is present.
#
# GitHub can't fetch by a short SHA, so the short PIN is resolved to a full
# 40-hex SHA via the API first (falls back to a full fetch if the API is down).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ="$(cd "$HERE/.." && pwd)"
SRC="$PROJ/src"
PIN="${PIN:-919d0ae}"
UPSTREAM="${UPSTREAM:-https://github.com/XTLS/Xray-core}"
SLUG="${SLUG:-XTLS/Xray-core}"

resolve_sha() {
	local s
	s="$(curl -sS -m 20 "https://api.github.com/repos/$SLUG/commits/$PIN" \
		| sed -n 's/.*"sha":[[:space:]]*"\([0-9a-f]\{40\}\)".*/\1/p' | head -1)"
	[ -n "$s" ] && echo "$s"
}

if [ -d "$SRC/.git" ] && git -C "$SRC" cat-file -e "${PIN}^{commit}" 2>/dev/null; then
	echo "[ok] src already has $PIN"
	exit 0
fi

FULL="$(resolve_sha || true)"
[ -n "$FULL" ] && echo "[i] $PIN -> $FULL"

rm -rf "$SRC"; mkdir -p "$SRC"
git -C "$SRC" init -q
git -C "$SRC" remote add origin "$UPSTREAM"

if [ -n "$FULL" ] && git -C "$SRC" fetch -q --depth 1 origin "$FULL" 2>/dev/null; then
	git -C "$SRC" checkout -q FETCH_HEAD
else
	echo "[i] SHA fetch unavailable -> full fetch (slower)"
	git -C "$SRC" fetch -q origin
	git -C "$SRC" checkout -q "$PIN"
fi
echo "[done] src @ $(git -C "$SRC" rev-parse --short HEAD)"
