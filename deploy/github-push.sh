#!/usr/bin/env bash
# Push this repo to GitHub and let Actions build the image.
#
#   GITHUB_TOKEN=<pat> OWNER=<you> REPO=uknod bash deploy/github-push.sh
#
# Optional:
#   VISIBILITY=private|public   (only used when the repo is created) default private
#   BRANCH=main                 branch to push                        default main
#
# The token is read from the environment and passed to git through a temporary
# GIT_ASKPASS script — it is never written into .git/config or any file.
#
# Token scope: a classic PAT with `repo`. For a fine-grained token you need
# Contents: read/write, plus Administration: write only if the repo does not
# exist yet and you want this script to create it.
set -euo pipefail

: "${GITHUB_TOKEN:?set GITHUB_TOKEN=<your PAT>}"
: "${OWNER:?set OWNER=<github user or org>}"
REPO="${REPO:-uknod}"
VISIBILITY="${VISIBILITY:-private}"
BRANCH="${BRANCH:-main}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

lower() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

api() {
	curl -sS \
		-H "Authorization: Bearer $GITHUB_TOKEN" \
		-H "Accept: application/vnd.github+json" \
		-H "X-GitHub-Api-Version: 2022-11-28" "$@"
}

# --- create the repo if it doesn't exist --------------------------------------
if api "https://api.github.com/repos/$OWNER/$REPO" | grep -q '"full_name"'; then
	echo "[ok] $OWNER/$REPO already exists"
else
	PRIV=false; [ "$VISIBILITY" = "private" ] && PRIV=true
	echo "[i] creating $OWNER/$REPO (private=$PRIV)"
	api -X POST "https://api.github.com/user/repos" \
		-d "{\"name\":\"$REPO\",\"private\":$PRIV}" >/dev/null
fi

# --- push, without persisting the token --------------------------------------
cd "$ROOT"
ASKPASS="$(mktemp)"
trap 'rm -f "$ASKPASS"' EXIT
cat > "$ASKPASS" <<'EOF'
#!/bin/sh
case "$1" in
  *[Uu]sername*) echo "x-access-token" ;;
  *[Pp]assword*) echo "$GITHUB_TOKEN" ;;
esac
EOF
chmod +x "$ASKPASS"
export GIT_ASKPASS="$ASKPASS"
export GIT_TERMINAL_PROMPT=0

git remote remove origin 2>/dev/null || true
git remote add origin "https://github.com/$OWNER/$REPO.git"
git push -u origin "$BRANCH"

IMG="ghcr.io/$(lower "$OWNER")/$(lower "$REPO")"
cat <<EOF

[done] pushed -> https://github.com/$OWNER/$REPO
Actions is now building the image. Watch it at:
  https://github.com/$OWNER/$REPO/actions
When it finishes, the image lives at:
  $IMG:latest

Pull it from any host (public package):
  docker pull $IMG:latest
EOF
