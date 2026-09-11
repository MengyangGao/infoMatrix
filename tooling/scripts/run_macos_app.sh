#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
"$ROOT_DIR/tooling/scripts/package_macos_release.sh"
exec "$ROOT_DIR/dist/InfoMatrix.app/Contents/MacOS/InfoMatrix" "$@"
