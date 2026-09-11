#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"
python3 tooling/scripts/version.py
python3 -m unittest discover -s tooling/tests -v
(cd core && cargo fmt --all --check && cargo clippy --locked --workspace --all-targets -- -D warnings && cargo test --locked --workspace)
(cd packages/npm && npm ci && npm test && npm pack --dry-run)
tooling/scripts/build_flutter_ffi.sh
case "$(uname -s)" in Darwin) library=libffi_bridge.dylib ;; Linux) library=libffi_bridge.so ;; MINGW*|MSYS*) library=ffi_bridge.dll ;; *) exit 2 ;; esac
export INFOMATRIX_FFI_LIB_PATH="$ROOT_DIR/core/target/debug/$library"
python3 tooling/scripts/smoke_core.py --library "$INFOMATRIX_FFI_LIB_PATH"
(cd apps/flutter && flutter pub get --enforce-lockfile && dart format --output=none --set-exit-if-changed lib test integration_test && flutter analyze && flutter test)
if [[ "$(uname -s)" == Darwin ]]; then
  tooling/scripts/build_apple_xcframework.sh
  (cd apps/apple && swift test --disable-sandbox)
  export INFOMATRIX_APPLE_CORE_READY=1
  tooling/scripts/package_macos_release.sh
  tooling/scripts/package_ios_release.sh
fi
echo "Available-host release checks passed. Other desktop targets require their native CI runners."
