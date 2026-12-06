#!/usr/bin/env python3
"""Source-level camouflage patch for the edge-core tree (Xray-core fork).

Problem it fixes
----------------
Xray's WebSocket *and* split-HTTP (XHTTP) listeners are plain Go
`http.Server`s whose handler answers **404** to every request that is not a
genuine proxy request on the exact secret path:

    transport/internet/websocket/hub.go   ServeHTTP -> http.StatusNotFound
    transport/internet/splithttp/hub.go   ServeHTTP -> http.StatusNotFound

A "strict" PaaS runs an HTTP liveness probe (usually GET "/" or /healthz).
It gets 404, marks the instance unhealthy, and stops it. Neither transport
has a config-level fallback (`websocket.Config` has no Fallback field), so
this has to be a source fix — which is fine, because this project already
builds from a source tree it mutates with sed.

What it does
------------
For WS: a request with no `Upgrade` header (health probes, scanners,
browsers) gets a normal-looking 200 + tiny HTML page. Only real WebSocket
upgrades fall through to the original host/path validation.

For XHTTP: a request whose path is not under the secret prefix gets the same
200 page instead of 404. Genuine XHTTP traffic uses the secret path, so it is
unaffected.

Run it on the re-moduled tree BEFORE `go build`. Anchors are matched
verbatim; if an anchor is missing the script exits non-zero, so an upstream
change fails the build loudly instead of silently doing nothing.

Usage:  camouflage.py <tree-root>
"""
import sys
import pathlib

# No double quotes -> drops straight into a Go string literal.
PAGE = (
    "<!doctype html><html lang='en'><head><meta charset='utf-8'>"
    "<title>Static</title></head><body><h1>OK</h1>"
    "<p>static asset host</p></body></html>"
)
GO_PAGE = '"' + PAGE + '"'

PATCHES = [
    # ---- WebSocket listener ----------------------------------------------
    (
        "transport/internet/websocket/hub.go",
        "func (h *requestHandler) ServeHTTP(writer http.ResponseWriter, request *http.Request) {\n"
        "\tif len(h.host) > 0 && !internet.IsValidHTTPHost(request.Host, h.host) {\n",
        "func (h *requestHandler) ServeHTTP(writer http.ResponseWriter, request *http.Request) {\n"
        "\t// camouflage: plain HTTP (health probes / scanners / browsers) gets a\n"
        "\t// normal page instead of a bare 404. Only real WebSocket upgrades\n"
        "\t// fall through to the host/path validation below.\n"
        "\tif request.Header.Get(\"Upgrade\") == \"\" {\n"
        "\t\twriter.Header().Set(\"Content-Type\", \"text/html; charset=utf-8\")\n"
        "\t\twriter.WriteHeader(http.StatusOK)\n"
        "\t\t_, _ = writer.Write([]byte(" + GO_PAGE + "))\n"
        "\t\treturn\n"
        "\t}\n"
        "\tif len(h.host) > 0 && !internet.IsValidHTTPHost(request.Host, h.host) {\n",
    ),
    # ---- split-HTTP (XHTTP) listener -------------------------------------
    (
        "transport/internet/splithttp/hub.go",
        "\tif !strings.HasPrefix(request.URL.Path, h.path) {\n"
        "\t\terrors.LogInfo(context.Background(), \"failed to validate path, request:\", request.URL.Path, \", config:\", h.path)\n"
        "\t\twriter.WriteHeader(http.StatusNotFound)\n"
        "\t\treturn\n"
        "\t}\n",
        "\tif !strings.HasPrefix(request.URL.Path, h.path) {\n"
        "\t\t// camouflage: non-proxy paths (health probes / scanners / browsers)\n"
        "\t\t// get a normal page instead of a bare 404.\n"
        "\t\twriter.Header().Set(\"Content-Type\", \"text/html; charset=utf-8\")\n"
        "\t\twriter.WriteHeader(http.StatusOK)\n"
        "\t\t_, _ = writer.Write([]byte(" + GO_PAGE + "))\n"
        "\t\treturn\n"
        "\t}\n",
    ),
]


def main(root: str) -> int:
    base = pathlib.Path(root)
    touched = 0
    for rel, old, new in PATCHES:
        p = base / rel
        if not p.exists():
            print(f"[skip] {rel}: not in tree (transport not built)")
            continue
        src = p.read_text()
        if new in src:
            print(f"[ok]   {rel}: already patched")
            continue
        if old not in src:
            print(f"[FAIL] {rel}: anchor not found — upstream changed, fix the anchor")
            return 1
        p.write_text(src.replace(old, new, 1))
        print(f"[done] {rel}: patched")
        touched += 1
    print(f"patched {touched} file(s)")
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print(__doc__)
        sys.exit(2)
    sys.exit(main(sys.argv[1]))
