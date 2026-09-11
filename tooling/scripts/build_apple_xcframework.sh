#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CORE_DIR="${ROOT_DIR}/core"
APPLE_DIR="${ROOT_DIR}/apps/apple"
SHARED_DIR="${APPLE_DIR}/Shared"
mkdir -p "${ROOT_DIR}/.derivedData"
BUILD_DIR="$(mktemp -d "${ROOT_DIR}/.derivedData/xcframework.XXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT
XCFRAMEWORK_NAME="InfoMatrixCore.xcframework"
OUTPUT_PATH="${APPLE_DIR}/Frameworks/${XCFRAMEWORK_NAME}"

mkdir -p "${BUILD_DIR}"
mkdir -p "$(dirname "${OUTPUT_PATH}")"

# Targets
MACOS_ARM64="aarch64-apple-darwin"
MACOS_X86_64="x86_64-apple-darwin"
IOS_ARM64="aarch64-apple-ios"
IOS_SIM_ARM64="aarch64-apple-ios-sim"
IOS_SIM_X86_64="x86_64-apple-ios"

export MACOSX_DEPLOYMENT_TARGET="${INFOMATRIX_MACOS_DEPLOYMENT_TARGET:-14.0}"
export IPHONEOS_DEPLOYMENT_TARGET="${INFOMATRIX_IOS_DEPLOYMENT_TARGET:-17.0}"

echo "Installing Rust targets..."
rustup target add $MACOS_ARM64 $MACOS_X86_64 $IOS_ARM64 $IOS_SIM_ARM64 $IOS_SIM_X86_64

# Ensure rustup-managed toolchain takes precedence over Homebrew
RUSTUP_BIN="$(dirname "$(rustup which rustc)")"
export PATH="${RUSTUP_BIN}:${PATH}"

echo "Building Rust core for all Apple targets..."
(
    cd "${CORE_DIR}"
    cargo build --release --locked -p ffi_bridge --target $MACOS_ARM64
    cargo build --release --locked -p ffi_bridge --target $MACOS_X86_64
    cargo build --release --locked -p ffi_bridge --target $IOS_ARM64
    cargo build --release --locked -p ffi_bridge --target $IOS_SIM_ARM64
    cargo build --release --locked -p ffi_bridge --target $IOS_SIM_X86_64
)

# Prepare platform libraries
mkdir -p "${BUILD_DIR}/macOS"
lipo -create \
    "${CORE_DIR}/target/${MACOS_ARM64}/release/libffi_bridge.a" \
    "${CORE_DIR}/target/${MACOS_X86_64}/release/libffi_bridge.a" \
    -output "${BUILD_DIR}/macOS/libInfoMatrixCore.a"

mkdir -p "${BUILD_DIR}/iOS"
cp "${CORE_DIR}/target/${IOS_ARM64}/release/libffi_bridge.a" "${BUILD_DIR}/iOS/libInfoMatrixCore.a"

mkdir -p "${BUILD_DIR}/iOS-simulator"
lipo -create \
    "${CORE_DIR}/target/${IOS_SIM_ARM64}/release/libffi_bridge.a" \
    "${CORE_DIR}/target/${IOS_SIM_X86_64}/release/libffi_bridge.a" \
    -output "${BUILD_DIR}/iOS-simulator/libInfoMatrixCore.a"

# Prepare Headers
mkdir -p "${BUILD_DIR}/Headers"
cp "${SHARED_DIR}/InfoMatrixCore.h" "${BUILD_DIR}/Headers/"
cp "${SHARED_DIR}/module.modulemap" "${BUILD_DIR}/Headers/"

# Create and validate the replacement before removing the previous build.
STAGING_DIR="$(mktemp -d "${BUILD_DIR}/staging.XXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT
xcodebuild -create-xcframework \
    -library "${BUILD_DIR}/macOS/libInfoMatrixCore.a" -headers "${BUILD_DIR}/Headers" \
    -library "${BUILD_DIR}/iOS/libInfoMatrixCore.a" -headers "${BUILD_DIR}/Headers" \
    -library "${BUILD_DIR}/iOS-simulator/libInfoMatrixCore.a" -headers "${BUILD_DIR}/Headers" \
    -output "${STAGING_DIR}/${XCFRAMEWORK_NAME}"

plutil -lint "${STAGING_DIR}/${XCFRAMEWORK_NAME}/Info.plist"
rm -rf "${OUTPUT_PATH}"
mv "${STAGING_DIR}/${XCFRAMEWORK_NAME}" "${OUTPUT_PATH}"

echo "XCFramework created at: ${OUTPUT_PATH}"
