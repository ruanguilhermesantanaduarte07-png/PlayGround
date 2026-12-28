#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
PORT="${PORT:-3000}"
STATIC_DIR="$PROJECT_DIR"
METADATA_DIR="${OPENCODE_WEB_DIR:-${RUNNER_TEMP:-/home/runner/work/_temp}/omgithub-web}"
METADATA_FILE="$METADATA_DIR/deployment-output.json"

/usr/bin/time -p mkdir -p "$METADATA_DIR"
/usr/bin/time -p python3 -c 'import json, os, sys; json.dump({"project": os.path.realpath(sys.argv[1]), "directory": os.path.realpath(sys.argv[2])}, open(sys.argv[3], "w"))' "$PROJECT_DIR" "$STATIC_DIR" "$METADATA_FILE"

printf 'Serving static project from %s on port %s\n' "$STATIC_DIR" "$PORT"
exec /usr/bin/time -p python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$STATIC_DIR"
