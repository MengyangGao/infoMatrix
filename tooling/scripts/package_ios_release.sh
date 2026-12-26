#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=tooling/scripts/release_common.sh
source "$ROOT_DIR/tooling/scripts/release_common.sh"
APPLE_DIR="$ROOT_DIR/apps/apple"
PROJECT="$APPLE_DIR/XcodeGen/InfoMatrix.xcodeproj"
RELEASE_DIR="$ROOT_DIR/dist/releases/ios"
DERIVED_DATA="$ROOT_DIR/.derivedData/ios-release"
IOS_DEVICE_RELEASE="${INFOMATRIX_IOS_DEVICE_RELEASE:-0}"
if [[ "${INFOMATRIX_REQUIRE_DEVICE_RELEASE:-0}" == 1 && "$IOS_DEVICE_RELEASE" != 1 ]]; then
  echo 'A device release requires INFOMATRIX_IOS_DEVICE_RELEASE=1 and matching signing material.' >&2; exit 1
fi
if [[ "$IOS_DEVICE_RELEASE" == 1 && ( -z "${INFOMATRIX_IOS_TEAM_ID:-}" || -z "${INFOMATRIX_IOS_EXPORT_METHOD:-}" ) ]]; then
  echo 'A device release needs a team ID and export method.' >&2; exit 1
fi
mkdir -p "$RELEASE_DIR" "$DERIVED_DATA"
if [[ "${INFOMATRIX_APPLE_CORE_READY:-0}" != 1 ]]; then "$ROOT_DIR/tooling/scripts/build_apple_xcframework.sh"; fi
(cd "$APPLE_DIR/XcodeGen" && xcodegen generate)
xcodebuild -project "$PROJECT" -scheme InfoMatrix-iOS -configuration Release \
  -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath "$DERIVED_DATA" \
  MARKETING_VERSION="${INFOMATRIX_VERSION%%-*}" CURRENT_PROJECT_VERSION="$INFOMATRIX_BUILD_NUMBER" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build > "$DERIVED_DATA/simulator-build.log" 2>&1 || { tail -60 "$DERIVED_DATA/simulator-build.log" >&2; exit 1; }
APP_PATH="$DERIVED_DATA/Build/Products/Release-iphonesimulator/InfoMatrix-iOS.app"
[[ -d "$APP_PATH" ]] || { echo "Missing simulator app: $APP_PATH" >&2; exit 1; }
test -s "$APP_PATH/Assets.car"
plutil -lint "$APP_PATH/PrivacyInfo.xcprivacy"
plutil -extract CFBundleIcons xml1 -o /dev/null "$APP_PATH/Info.plist"
plutil -extract UILaunchScreen xml1 -o /dev/null "$APP_PATH/Info.plist"
ditto -c -k --sequesterRsrc --keepParent "$APP_PATH" "$RELEASE_DIR/InfoMatrix-iOS-simulator.zip"
if [[ "$IOS_DEVICE_RELEASE" == 1 ]]; then
  ARCHIVE_PATH="$DERIVED_DATA/InfoMatrix-iOS.xcarchive"
  xcodebuild -project "$PROJECT" -scheme InfoMatrix-iOS -configuration Release \
    DEVELOPMENT_TEAM="$INFOMATRIX_IOS_TEAM_ID" CODE_SIGN_STYLE="${INFOMATRIX_IOS_SIGNING_STYLE:-automatic}" \
    MARKETING_VERSION="${INFOMATRIX_VERSION%%-*}" CURRENT_PROJECT_VERSION="$INFOMATRIX_BUILD_NUMBER" \
    -destination 'generic/platform=iOS' -archivePath "$ARCHIVE_PATH" -allowProvisioningUpdates archive
  EXPORT_OPTIONS="${INFOMATRIX_IOS_EXPORT_OPTIONS_PLIST:-$DERIVED_DATA/export-options.plist}"
  if [[ -z "${INFOMATRIX_IOS_EXPORT_OPTIONS_PLIST:-}" ]]; then
    INFOMATRIX_EXPORT_OPTIONS="$EXPORT_OPTIONS" python3 - <<'PY'
import os, plistlib
with open(os.environ['INFOMATRIX_EXPORT_OPTIONS'], 'wb') as stream:
    plistlib.dump({'method': os.environ['INFOMATRIX_IOS_EXPORT_METHOD'], 'teamID': os.environ['INFOMATRIX_IOS_TEAM_ID'], 'signingStyle': os.environ.get('INFOMATRIX_IOS_SIGNING_STYLE', 'automatic')}, stream)
PY
  fi
  xcodebuild -exportArchive -archivePath "$ARCHIVE_PATH" -exportOptionsPlist "$EXPORT_OPTIONS" \
    -allowProvisioningUpdates -exportPath "$DERIVED_DATA/export"
  cp "$DERIVED_DATA/export/InfoMatrix-iOS.ipa" "$RELEASE_DIR/InfoMatrix-iOS.ipa"
  signing=signed
else
  rm -f "$RELEASE_DIR/InfoMatrix-iOS.ipa"
  signing=unsigned
fi
python3 "$ROOT_DIR/tooling/scripts/release_manifest.py" ios "$RELEASE_DIR" --signing "$signing"
echo "Simulator app: $APP_PATH"
