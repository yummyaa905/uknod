#!/usr/bin/env bash
# Build the image and push it to a registry, for PaaS platforms that deploy
# from a pre-built image instead of building from the Dockerfile.
#
#   REGISTRY=registry.example.com/you TAG=v1 bash deploy/push.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REGISTRY="${REGISTRY:?set REGISTRY, e.g. REGISTRY=registry.example.com/you}"
TAG="${TAG:-latest}"
REF="$REGISTRY/edge:$TAG"

echo "[i] building $REF"
docker build -t "$REF" "$ROOT"
echo "[i] pushing $REF"
docker push "$REF"

cat <<EOF

pushed: $REF

Deploy it on a PaaS that takes an image reference, e.g.:
  Cloud Run : gcloud run deploy edge --image "$REF" --port 8080 --allow-unauthenticated \\
                --set-env-vars TRANSPORT=xhttp,UUID=<uuid>
  Koyeb     : koyeb app init edge --docker "$REF" --ports 8080:http --env UUID=<uuid>
  Fly.io    : point fly.toml at the image, or keep using the Dockerfile build.
EOF
