#!/bin/sh
#
# build.sh — build the opencode sandbox image used by sbx.
#
#   ./build.sh                 # build opencodesbx:1.1 (or $SBX_IMAGE)
#   ./build.sh --no-cache      # extra args go straight to docker build
#
# The build context is this script's folder, so it works from anywhere.
#
set -eu

IMAGE="${SBX_IMAGE:-opencodesbx:1.1}"
DIR="$(cd "$(dirname "$0")" && pwd)"

if ! docker info >/dev/null 2>&1; then
	echo "build.sh: docker daemon not reachable — start Docker Desktop and retry." >&2
	exit 1
fi

# --- secrets: render opencode.json template + opencode.key -> opencode.local.json ---
# opencode.json (tracked) carries __OPENCODE_API_KEY__ placeholders; the real
# key lives in opencode.key (gitignored). The rendered opencode.local.json
# (gitignored) is what the Dockerfile COPYs into the image.
if [ ! -f "$DIR/opencode.key" ]; then
	echo "build.sh: missing opencode.key — create it in this folder with your API key (one line)." >&2
	exit 1
fi
python3 - "$DIR" <<'PYEOF'
import json, pathlib, sys
d = pathlib.Path(sys.argv[1])
key = (d / "opencode.key").read_text().strip()
def fill(o):
	if isinstance(o, str): return o.replace("__OPENCODE_API_KEY__", key)
	if isinstance(o, list): return [fill(x) for x in o]
	if isinstance(o, dict): return {k: fill(v) for k, v in o.items()}
	return o
cfg = fill(json.loads((d / "opencode.json").read_text()))
(d / "opencode.local.json").write_text(json.dumps(cfg, indent=2) + "\n")
PYEOF
echo "build.sh: rendered opencode.local.json (opencode.json template + opencode.key)"

# Remember the old image so we can drop it once the new one is built.
OLD_ID="$(docker image inspect -f '{{.Id}}' "$IMAGE" 2>/dev/null || true)"

docker build -t "$IMAGE" "$@" "$DIR"

NEW_ID="$(docker image inspect -f '{{.Id}}' "$IMAGE" 2>/dev/null || echo)"
if [ -n "$OLD_ID" ] && [ "$OLD_ID" != "$NEW_ID" ]; then
	if err="$(docker rmi "$OLD_ID" 2>&1)"; then
		echo "build.sh: removed previous image ${OLD_ID#sha256:}"
	elif ! docker image inspect "$OLD_ID" >/dev/null 2>&1; then
		# rmi said "no such image": something already reclaimed it — that's fine.
		echo "build.sh: previous image ${OLD_ID#sha256:} was already gone"
	else
		# rmi refuses while ANY container references the image — even a
		# stopped/exited one (docker ps alone won't show those; use ps -a).
		pinned="$(docker ps -a --filter ancestor="$OLD_ID" --format '{{.ID}}  {{.Names}}  {{.State}}' 2>/dev/null || true)"
		if [ -n "$pinned" ]; then
			echo "build.sh: note: previous image is pinned by container(s):" >&2
			printf '%s\n' "$pinned" | sed 's/^/  /' >&2
			echo "build.sh: remove with 'docker rm -f <name>' (or 'sbx down <name>'), then 'docker image prune' reclaims it" >&2
		else
			echo "build.sh: note: could not remove previous image${err:+ — $err}" >&2
		fi
	fi
fi

docker images --format '{{.Repository}}:{{.Tag}}  {{.ID}}  {{.Size}}' "$IMAGE"
echo "build.sh: done — run 'sbx' from any project folder."
