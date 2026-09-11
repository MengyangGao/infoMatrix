# macOS target

SwiftUI is the primary Apple shell. `tooling/scripts/run_macos_app.sh` builds and runs `dist/InfoMatrix.app` directly through the native Rust bridge. No HTTP server is required.

Use an isolated `INFOMATRIX_DB_PATH` for fixture testing. Local ad-hoc builds have no CloudKit entitlements and are not notarized. [Release instructions](../../../docs/release.md) describe universal ZIP/DMG packaging and optional Developer ID signing.
