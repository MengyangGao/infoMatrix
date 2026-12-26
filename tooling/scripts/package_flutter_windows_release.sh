#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=tooling/scripts/release_common.sh
source "$ROOT_DIR/tooling/scripts/release_common.sh"
FLUTTER_DIR="$ROOT_DIR/apps/flutter"
RELEASE_DIR="$ROOT_DIR/dist/releases/windows"
STAGE_DIR="$ROOT_DIR/.derivedData/windows-release"
BUILD_DIR="$FLUTTER_DIR/build/windows/x64/runner/Release"
mkdir -p "$RELEASE_DIR"
(cd "$FLUTTER_DIR" && flutter build windows --release --build-name "$INFOMATRIX_VERSION" --build-number "$INFOMATRIX_BUILD_NUMBER")
"$ROOT_DIR/tooling/scripts/build_flutter_ffi.sh" x86_64-pc-windows-msvc release
cp "$ROOT_DIR/core/target/x86_64-pc-windows-msvc/release/ffi_bridge.dll" "$BUILD_DIR/ffi_bridge.dll"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR"
cp -R "$BUILD_DIR/." "$STAGE_DIR/"
[[ -f "$STAGE_DIR/infomatrix_shell.exe" ]] || { echo 'Missing Flutter executable' >&2; exit 1; }
mv "$STAGE_DIR/infomatrix_shell.exe" "$STAGE_DIR/InfoMatrix.exe"
# Pass paths as data, including apostrophes and spaces in a Windows username.
INFOMATRIX_ZIP_SOURCE="$(cygpath -w "$STAGE_DIR")"
INFOMATRIX_ZIP_TARGET="$(cygpath -w "$RELEASE_DIR/InfoMatrix-windows-x64.zip")"
export INFOMATRIX_ZIP_SOURCE INFOMATRIX_ZIP_TARGET
# PowerShell expands these environment variables; the shell passes them literally.
# shellcheck disable=SC2016
powershell.exe -NoProfile -NonInteractive -Command 'Compress-Archive -Path (Join-Path $env:INFOMATRIX_ZIP_SOURCE "*") -DestinationPath $env:INFOMATRIX_ZIP_TARGET -Force'
if [[ "${INFOMATRIX_BUILD_MSIX:-0}" == 1 ]]; then
  (cd "$FLUTTER_DIR" && dart run msix:create --build-windows false --output-path "$RELEASE_DIR" --output-name InfoMatrix-windows-x64)
fi
if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
  git -C "$ROOT_DIR" status --short
  git -C "$ROOT_DIR" diff --stat
fi
python3 "$ROOT_DIR/tooling/scripts/release_manifest.py" windows "$RELEASE_DIR" --signing unsigned
