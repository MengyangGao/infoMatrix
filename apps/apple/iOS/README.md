# iOS target

The iOS app shares `apps/apple/Shared` with macOS and links a generated Rust XCFramework. Run `tooling/scripts/package_ios_release.sh` from the root. The simulator ZIP is written to `dist/releases/ios`; the app bundle remains in `.derivedData/ios-release/Build/Products/Release-iphonesimulator`.

Rebuild the XCFramework whenever Rust changes. Device export and CloudKit require owner signing/provisioning; see [release instructions](../../../docs/release.md). Simulator validation is recorded in [the modernization report](../../../docs/modernization.md).
