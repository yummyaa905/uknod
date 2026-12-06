#!/usr/bin/env python3
"""Emit client configs for an edge deployment.

    client.py --uuid UUID --host cdn.example.com [--port 443]
              [--path /assets/app-8f21.js] [--transport ws|xhttp] [--name edge] [--format all]

Outputs:
  * vless:// share URI      — works in Xray/any modern client, both transports.
  * sing-box outbound JSON  — ws only.
  * clash/mihomo proxy      — ws only.

Why ws-only for sing-box/clash: mihomo has no native split-HTTP transport, and
sing-box's mapping of XHTTP depends on the client version. Rather than emit a
config that is *probably* wrong, those two are emitted only for the ws
transport; for XHTTP use the vless:// URI with an Xray-based client.
"""
import argparse
import json
from urllib.parse import urlencode, quote


def vless_uri(a):
    q = {
        "type": "xhttp" if a.transport in ("xhttp", "splithttp") else "ws",
        "security": "tls",
        "sni": a.host,
        "host": a.host,
        "path": a.path,
    }
    if a.transport in ("xhttp", "splithttp"):
        q["mode"] = "auto"
    return f"vless://{a.uuid}@{a.host}:{a.port}?{urlencode(q, safe='/')}#{quote(a.name)}"


def singbox(a):
    if a.transport not in ("ws",):
        return None
    return {
        "type": "vless",
        "tag": a.name,
        "server": a.host,
        "server_port": a.port,
        "uuid": a.uuid,
        "flow": "",
        "packet_encoding": "xudp",
        "tls": {"enabled": True, "server_name": a.host,
                "utls": {"enabled": True, "fingerprint": "chrome"}},
        "transport": {"type": "ws", "path": a.path, "headers": {"Host": a.host}},
    }


def clash(a):
    if a.transport not in ("ws",):
        return None
    return {
        "name": a.name,
        "type": "vless",
        "server": a.host,
        "port": a.port,
        "uuid": a.uuid,
        "network": "ws",
        "tls": True,
        "servername": a.host,
        "udp": True,
        "ws-opts": {"path": a.path, "headers": {"Host": a.host}},
        "client-fingerprint": "chrome",
    }


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--uuid", required=True)
    p.add_argument("--host", required=True)
    p.add_argument("--port", type=int, default=443)
    p.add_argument("--path", default="/assets/app-8f21.js")
    p.add_argument("--transport", choices=["ws", "xhttp"], default="xhttp")
    p.add_argument("--name", default="edge")
    p.add_argument("--format", default="all",
                   choices=["all", "uri", "singbox", "clash"])
    a = p.parse_args()

    out = []
    if a.format in ("all", "uri"):
        out.append(("vless:// URI", vless_uri(a)))
    if a.format in ("all", "singbox"):
        sb = singbox(a)
        out.append(("sing-box outbound", json.dumps(sb, indent=2) if sb
                    else "/* skipped: XHTTP needs an Xray-based client */"))
    if a.format in ("all", "clash"):
        cl = clash(a)
        out.append(("clash/mihomo proxy", json.dumps(cl, indent=2) if cl
                    else "# skipped: mihomo has no native splithttp transport"))

    for title, body in out:
        print(f"### {title}\n{body}\n")


if __name__ == "__main__":
    main()
