#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CORE_DIR="$ROOT_DIR/core"
TARGET="${1:-}"
PROFILE="${2:-debug}"
case "$PROFILE" in debug|release) ;; *) echo "Profile must be debug or release" >&2; exit 2 ;; esac
RUSTUP_BIN="$(dirname "$(rustup which rustc)")"
export PATH="$RUSTUP_BIN:$PATH"
[[ -z "$TARGET" ]] || rustup target add "$TARGET"
args=(build --locked -p ffi_bridge)
[[ -z "$TARGET" ]] || args+=(--target "$TARGET")
[[ "$PROFILE" != release ]] || args+=(--release)

if [[ "$TARGET" == *android* ]]; then
  sdk_root="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
  ndk_root="${ANDROID_NDK_HOME:-${ANDROID_NDK_ROOT:-${sdk_root}/ndk/28.2.13676358}}"
  case "$(uname -s)" in
    Darwin) host_tag=darwin-x86_64 ;;
    Linux) host_tag=linux-x86_64 ;;
    MINGW*|MSYS*) host_tag=windows-x86_64 ;;
    *) echo "Unsupported Android build host" >&2; exit 2 ;;
  esac
  case "$TARGET" in
    aarch64-linux-android) clang_target=aarch64-linux-android ;;
    armv7-linux-androideabi) clang_target=armv7a-linux-androideabi ;;
    x86_64-linux-android) clang_target=x86_64-linux-android ;;
    *) echo "Unsupported Flutter Android target: $TARGET" >&2; exit 2 ;;
  esac
  tool_dir="$ndk_root/toolchains/llvm/prebuilt/$host_tag/bin"
  linker="$tool_dir/${clang_target}24-clang"
  [[ -x "$linker" ]] || { echo "Install NDK 28.2.13676358 or set ANDROID_NDK_HOME. Missing: $linker" >&2; exit 1; }
  env_name="$(printf '%s' "$TARGET" | tr '[:lower:]-' '[:upper:]_')"
  export "CARGO_TARGET_${env_name}_LINKER=$linker"
  export "CC_${TARGET//-/_}=$linker"
  export "AR_${TARGET//-/_}=$tool_dir/llvm-ar"
  # Retain unwind support for the C-ABI panic boundary and align shared objects for 16 KiB devices.
  export RUSTFLAGS="${RUSTFLAGS:-} -C link-arg=-Wl,-z,max-page-size=16384"
fi

(cd "$CORE_DIR" && cargo "${args[@]}")
output_base="${CARGO_TARGET_DIR:-$CORE_DIR/target}"
[[ "$output_base" == /* ]] || output_base="$CORE_DIR/$output_base"
[[ -z "$TARGET" ]] || output_base="$output_base/$TARGET"
case "${TARGET:-$(uname -s)}" in
  *windows*|MINGW*|MSYS*) lib_name=ffi_bridge.dll ;;
  *android*|*linux*|Linux) lib_name=libffi_bridge.so ;;
  *apple*|Darwin) lib_name=libffi_bridge.dylib ;;
  *) echo "Unsupported target: $TARGET" >&2; exit 2 ;;
esac
lib_path="$output_base/$PROFILE/$lib_name"
[[ -f "$lib_path" ]] || { echo "Missing built library: $lib_path" >&2; exit 1; }
echo "Built Rust FFI library: $lib_path"
