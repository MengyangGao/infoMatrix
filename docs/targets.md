# Product targets

InfoMatrix prioritizes a usable local library: subscribe, read, search, save pages and edit notes. Keep direct-feed subscription fast, discovery explainable, errors visible and data recoverable. Rust owns the shared behavior; the shells use platform navigation and permissions.

| Platform | Primary package | Additional package |
| --- | --- | --- |
| macOS 14+ | `InfoMatrix-macos.dmg` | universal `InfoMatrix-macos.zip` |
| iOS 17+ | `InfoMatrix-iOS-simulator.zip` for development | signed IPA when configured |
| Windows x64 | `InfoMatrix-windows-x64.zip` | MSIX opt-in, signing/setup required |
| Ubuntu 24.04 x64 | `InfoMatrix-linux-x64.deb` | tar.gz with the same GTK/glibc runtime requirements |
| Android API 24+ | APK | AAB; development packages have `-preview` names |

The matrix is the build target, not a claim that every platform has been tested on every release. [Validation](modernization.md) records this revision's evidence. visionOS is a future target without an XCFramework slice. The Flutter macOS target is a development harness; the shipped Apple UI is SwiftUI.

Next priorities are live signed distribution, Windows/Linux runner validation, backup/export ergonomics, large-library profiling, and remote sync correctness. No AI layer is planned as a requirement for reading or organizing the library.
