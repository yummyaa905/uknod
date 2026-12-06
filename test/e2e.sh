#!/usr/bin/env bash
# Real-traffic end-to-end: patched server + stock Xray client + curl.
# Also asserts the camouflage fix: GET / must answer 200, not 404.
#
#   bash test/e2e.sh --transport ws
#   bash test/e2e.sh --transport xhttp
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJ="$(cd "$HERE/.." && pwd)"
EDGE="${EDGE:-$PROJ/bin/edge.core}"
CLIENT="${CLIENT:-$(command -v xray || true)}"

TRANSPORT=ws; PORT=18080; SOCKS=11080
while [ $# -gt 0 ]; do
	case "$1" in
		--transport) TRANSPORT="$2"; shift 2 ;;
		--port) PORT="$2"; shift 2 ;;
		*) echo "unknown arg: $1"; exit 2 ;;
	esac
done

[ -x "$EDGE" ] || { echo "no server binary at $EDGE (run: make build)"; exit 1; }
[ -n "$CLIENT" ] || { echo "no xray client found; set CLIENT=/path/to/xray"; exit 1; }

UUID="$(cat /proc/sys/kernel/random/uuid)"
PATH_URI="/assets/app-8f21.js"
WORK="$(mktemp -d)"; SPID=""; CPID=""
cleanup() { [ -n "$CPID" ] && kill "$CPID" 2>/dev/null; [ -n "$SPID" ] && kill "$SPID" 2>/dev/null; rm -rf "$WORK"; }
trap cleanup EXIT

case "$TRANSPORT" in
	xhttp|splithttp)
		NET=splithttp
		STREAM='"network":"splithttp","splithttpSettings":{"host":"","path":"'"$PATH_URI"'","mode":"auto","xPaddingBytes":"100-1000"}' ;;
	*)
		NET=ws
		STREAM='"network":"ws","wsSettings":{"host":"","path":"'"$PATH_URI"'"}' ;;
esac

cat > "$WORK/server.json" <<EOF
{"log":{"loglevel":"warning","access":"none"},
 "inbounds":[{"tag":"in","listen":"127.0.0.1","port":$PORT,"protocol":"vless",
   "settings":{"clients":[{"id":"$UUID"}],"decryption":"none"},
   "streamSettings":{$STREAM}}],
 "outbounds":[{"tag":"out","protocol":"freedom","settings":{}}]}
EOF

cat > "$WORK/client.json" <<EOF
{"log":{"loglevel":"warning"},
 "inbounds":[{"tag":"socks","listen":"127.0.0.1","port":$SOCKS,"protocol":"socks","settings":{"udp":false}}],
 "outbounds":[{"tag":"proxy","protocol":"vless",
   "settings":{"vnext":[{"address":"127.0.0.1","port":$PORT,"users":[{"id":"$UUID","encryption":"none"}]}]},
   "streamSettings":{"network":"$NET","security":"none",
     "${NET}Settings":{"host":"","path":"$PATH_URI"}}}]}
EOF

wait_port() { # host port label
	local i=0
	while ! (exec 3<>"/dev/tcp/$1/$2") 2>/dev/null; do
		i=$((i+1)); [ "$i" -gt 60 ] && { echo "timeout waiting for $3 on $1:$2"; return 1; }
		sleep 0.1
	done
	exec 3>&- 2>/dev/null || true
}

echo "== transport=$TRANSPORT"
"$EDGE" run -c "$WORK/server.json" & SPID=$!
wait_port 127.0.0.1 "$PORT" server
"$CLIENT" run -c "$WORK/client.json" & CPID=$!
wait_port 127.0.0.1 "$SOCKS" client

CODE="$(curl -s -o /dev/null -w '%{http_code}' --max-time 10 "http://127.0.0.1:$PORT/" || true)"
echo "camouflage  GET / -> $CODE   (want 200)"

IP="$(curl -s --max-time 20 --socks5-hostname "127.0.0.1:$SOCKS" https://api.ipify.org || true)"
echo "egress      via proxy -> ${IP:-<failed>}"

[ "$CODE" = "200" ] || { echo "FAIL: camouflage not working"; exit 1; }
[ -n "$IP" ]       || { echo "FAIL: no egress through $TRANSPORT"; exit 1; }
echo "PASS: $TRANSPORT ok (health 200 + real egress)"
