#!/usr/bin/env python3
"""Fingerprint scanner + build gate for edge.core.

Counts *occurrences* (not lines) of known upstream / proxy-identity tokens by
scanning the raw bytes. Tokens whose replacement we control must end at 0; if
any survive, the de-brand step missed them and the build fails.

    scan.py <binary> [--no-gate] [--json]

Exit code: 0 if the gate passes (or --no-gate), 1 otherwise.
"""
import json
import sys

# Renamed by patchstrings.py -> must be 0 in a shipped binary.
# (>=4 bytes so random base64-ish substrings aren't counted as hits.)
GATE = [
    "Xray-core", "xray-core", "Xray", "xray", "V2Ray", "v2ray",
    "XTLS", "Xtls", "xtls", "xtls-rprx",
    "trojan", "shadowsocks", "vmess", "VLESS",
    "reality", "REALITY", "wireguard", "hysteria", "sing-box",
    "yggdrasil", "masque", "mKCP", "quic-go",
    "github.com/xtls", "github.com/apernet", "raw.githubusercontent.com/xtls",
]

# Informational only (generic deps / our own namespace / short tokens prone to
# false positives). Reported, never gated.
INFO = [
    "vless", "edge", "splithttp", "kcp", "grpc",
    "google.golang.org", "protobuf", "Go buildinf", "go1.",
    "gitlab.com/orph", "codeberg.org",
]


def count(data: bytes, patterns):
    return [(p, data.count(p.encode())) for p in patterns]


def main(argv) -> int:
    if not argv:
        print(__doc__)
        return 2
    path = argv[0]
    gate_on = "--no-gate" not in argv
    data = open(path, "rb").read()

    g = count(data, GATE)
    i = count(data, INFO)

    if "--json" in argv:
        print(json.dumps({"gate": dict(g), "info": dict(i),
                          "size": len(data)}, indent=2))
    else:
        print(f"file: {path}  ({len(data)} bytes)")
        print("-- gate (must be 0) --")
        for p, n in g:
            print(f"  {'OK ' if n == 0 else 'BAD'}  {p:<34} {n}")
        print("-- info (allowed) --")
        for p, n in i:
            print(f"  {p:<34} {n}")

    bad = [(p, n) for p, n in g if n > 0]
    if bad:
        print(f"\nGATE FAIL: {len(bad)} token(s) survived:", ", ".join(p for p, _ in bad))
        return 1 if gate_on else 0
    print("\nGATE PASS: no upstream identity tokens found")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
