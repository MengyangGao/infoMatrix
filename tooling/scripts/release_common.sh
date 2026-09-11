#!/usr/bin/env bash
# Source from packaging scripts after ROOT_DIR has been resolved.
version_from_file="$(cat "${ROOT_DIR}/VERSION")"
if [[ -n "${INFOMATRIX_VERSION:-}" && "${INFOMATRIX_VERSION#v}" != "$version_from_file" ]]; then
  echo "INFOMATRIX_VERSION must match VERSION ($version_from_file)" >&2
  exit 2
fi
INFOMATRIX_VERSION="$version_from_file"
INFOMATRIX_BUILD_NUMBER="${INFOMATRIX_BUILD_NUMBER:-$(python3 "${ROOT_DIR}/tooling/scripts/version.py" --build-number)}"
[[ "$INFOMATRIX_BUILD_NUMBER" =~ ^[1-9][0-9]*$ ]] || { echo "Build number must be a positive integer" >&2; exit 2; }
export INFOMATRIX_VERSION INFOMATRIX_BUILD_NUMBER
