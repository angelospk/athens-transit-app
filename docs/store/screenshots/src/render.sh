#!/usr/bin/env bash
# Current Android screenshots. Historical iPhone captures are not regenerated.
set -euo pipefail
exec python3 "$(dirname "$0")/../../launch-2026-12/render.py" "$@"
