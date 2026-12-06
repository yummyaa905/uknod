# syntax=docker/dockerfile:1
###############################################################################
# uknod — generic PaaS image
#
# Multi-stage build so ANY PaaS that builds from a Dockerfile works end to end:
# no pre-built binary, no host toolchain, no platform-specific CLI.
#
#   docker build -t edge .
#   docker run -p 8080:8080 -e UUID=$(cat /proc/sys/kernel/random/uuid) edge
#
# Stage 1 clones Xray-core at the pinned commit, re-modules it, applies the
# camouflage patch, compiles, de-brands and runs the fingerprint gate.
# Stage 2 is a minimal runtime — the platform terminates TLS at its edge, so
# the app only ever speaks plain HTTP internally.
###############################################################################

ARG BUSYBOX=busybox:1.36-musl
# xray-core@919d0ae's go.mod declares `go 1.27` and uses the `tool` directive
# (Go 1.24+), so the builder must be at least 1.27.
ARG GO=golang:1.27-bookworm

# --- stage 1: build edge.core from source ------------------------------------
FROM ${GO} AS builder

ARG PIN=919d0ae
ARG UPSTREAM=https://github.com/XTLS/Xray-core
ARG MOD=gitlab.com/orph/edge-core

# Debian-based toolchain: build.sh relies on GNU grep (-Z / --include), so a
# busybox/musl builder image would fail the re-module step.
RUN apt-get update \
 && apt-get install -y --no-install-recommends git python3 ca-certificates \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /proj
COPY Makefile ./
COPY build/ ./build/
COPY test/  ./test/

# fetch  -> clone xray-core @ PIN into src/
# build  -> re-module + camouflage + compile + de-brand -> bin/edge.core
# verify -> fingerprint gate (brand tokens must be 0, else the build fails)
RUN PIN="${PIN}" UPSTREAM="${UPSTREAM}" MOD="${MOD}" make fetch build verify

# --- stage 2: minimal runtime ------------------------------------------------
FROM ${BUSYBOX}

# No chmod layer here. edge.core keeps the executable bit produced by the
# builder (build.sh -> patchstrings.py carries the go-build mode over), and
# entry.sh is committed mode 100755 so COPY preserves it. A `RUN chmod` would
# re-copy the whole ~12 MB binary into a second layer (~12 MB wasted).
COPY --from=builder /proj/bin/edge.core /srv/edge
COPY entry.sh /usr/local/bin/entry.sh

# Generic PaaS defaults. PORT/BIND are overridden by the platform's own values.
ENV PORT=8080 \
    BIND=0.0.0.0 \
    TRANSPORT=xhttp \
    PATH_URI=/assets/app-8f21.js \
    LOGLEVEL=warning

EXPOSE 8080
ENTRYPOINT ["/usr/local/bin/entry.sh"]
