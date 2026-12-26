# InfoMatrix

**Feeds, saved pages, and notes. One library that lives on your device.**

InfoMatrix is a local-first reader built with a shared Rust core, SwiftUI on Apple platforms, and Flutter on Windows, Linux, and Android. Subscribe to RSS/Atom/JSON Feed, save a page for later, or write a note without an account or a server.

**[Download 0.3.0 preview](#downloads) · [中文安装与迁移指南](docs/downloads.md)**

![InfoMatrix macOS reader](docs/assets/macos-reader.png)

<details><summary>Search and mobile views</summary>

![Chinese library search on macOS](docs/assets/macos-search.png)
<img src="docs/assets/ios-reader.png" width="280" alt="InfoMatrix iPhone reader">
<img src="docs/assets/ios-editor.png" width="280" alt="Editing a note on iPhone">

</details>

Screenshots are captured from the running apps with local demo content. They are not design mockups.

## Downloads

**[下载与安装指南](docs/downloads.md) · [GitHub Releases](https://github.com/MengyangGao/infoMatrix/releases/tag/preview-0.3.0-2)**

| Platform | Direct downloads · 0.3.0 preview | Distribution |
| --- | --- | --- |
| macOS 14+, Apple silicon + Intel | [DMG](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-macos.dmg) · [ZIP](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-macos.zip) | Ad-hoc signed. Gatekeeper may block this unnotarized preview. |
| Windows x64 | [Portable ZIP](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-windows-x64.zip) | Unsigned. Extract all files before running InfoMatrix.exe. |
| Ubuntu 24.04 x64 | [DEB](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-linux-x64.deb) · [tar.gz](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-linux-x64.tar.gz) | Requires GTK 3 and compatible glibc. |
| Android 7.0+ | [Signed APK](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-android-release.apk) | Release key for direct installs. Back up your library before switching from the debug-signed preview. |
| iOS developers | [Simulator ZIP](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-iOS-simulator.zip) | Xcode Simulator only. No physical iPhone installer. |

Back up your existing library before upgrading. Desktop migrations are forward-only. **Do not uninstall an Android build that holds your only copy of a library.** The [release page](https://github.com/MengyangGao/infoMatrix/releases/tag/preview-0.3.0-2) includes SHA-256 manifests. The stable Homebrew and npm channels may still serve earlier versions.

Android direct downloads use the [release checksum file](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-android-release.SHA256SUMS) and [public signing certificate](https://github.com/MengyangGao/infoMatrix/releases/download/preview-0.3.0-2/InfoMatrix-android-release.cer). Certificate SHA-256 is `d2e974869d5927f85af67727d3a22df4964690f517c0013826b934ca34c7e99a`. The original preview APK has a different signing identity.

### Homebrew on macOS

Install the preview from this repository’s own tap. Back up your library first. Use either the preview or the stable cask, since both install `InfoMatrix.app`.

```bash
brew tap mengyanggao/infomatrix https://github.com/MengyangGao/infoMatrix.git
brew install --cask mengyanggao/infomatrix/infomatrix@preview
```

The preview is ad-hoc signed. Homebrew verifies the archive hash, but macOS may block an unnotarized download. The unversioned cask continues to track the older stable release. [Installation test](https://github.com/MengyangGao/infoMatrix/actions/runs/51893087522) · [更新与卸载说明](docs/downloads.md#用-homebrew-安装-macos-预览版)

## What works

- **Follow feeds:** direct subscription, website discovery with candidate selection, groups, and OPML import/export.
- **Read and organize:** unread, starred, later, archive, and feed scopes; SQLite FTS5 search with a Chinese/Japanese/Korean substring fallback.
- **Keep useful material:** saved webpages, explicit full-text capture, and editable notes. Captured full text survives later feed refreshes.
- **Carry your library:** versioned local JSON backups include subscriptions, notes, captured text, reading states, settings and sync records. Restore atomically into an empty library.
- **Stay responsive:** Swift calls run off the main actor; Flutter uses separate persistent workers for database and network requests.
- **Inspect failures:** bounded HTTP bodies, conditional refresh, persisted failure/backoff state, and notification audit records.
- **Keep local ownership:** SQLite storage, transactional state changes, and a replayable sync journal. Apple CloudKit is optional and still needs live account/provisioning validation.

No AI service, hosted database, or telemetry is required. Background refresh runs while the app is running; this is not a claim of unrestricted background execution on mobile operating systems. Apple notification delivery is implemented; Flutter does not yet deliver native notifications.

## Quick start

Use Rust **1.97.0** (pinned in `rust-toolchain.toml`), Flutter **3.44.8**, Python 3.10+, and Node 22+ for npm tooling. Apple builds additionally need full Xcode **26.3**, its iOS SDK, and XcodeGen. Select Xcode per command with `DEVELOPER_DIR` if your global developer path points to Command Line Tools.

### macOS app

```bash
brew install rustup xcodegen
export PATH="/opt/homebrew/opt/rustup/bin:$PATH" # Homebrew on Apple Silicon
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
tooling/scripts/run_macos_app.sh
```

The script builds the Rust XCFramework, packages `dist/InfoMatrix.app`, and runs it. No development HTTP server is needed. A local ad-hoc package does not have a notarization ticket or CloudKit entitlement.

### Rust core and Flutter development

```bash
cd core
cargo test --locked --workspace
cargo build --locked -p ffi_bridge
cd ../apps/flutter
flutter pub get --enforce-lockfile
flutter analyze
flutter test
```

The FFI tests load the library from `core/target/debug`, or `INFOMATRIX_FFI_LIB_PATH` when explicitly set. A missing library fails the tests. For an Android package:

```bash
# Requires Android SDK 36, build-tools 35 + 36, NDK 28.2.13676358, Java 17.
INFOMATRIX_ANDROID_ALLOW_DEBUG_SIGNING=1 tooling/scripts/package_flutter_android_release.sh
```

See [development](CONTRIBUTING.md) for platform setup, [release](docs/release.md) for all packaging commands, and [validation](docs/modernization.md) for tests actually run.

### Isolated demo library

```bash
python3 tooling/scripts/smoke_core.py --serve --demo-db /tmp/infomatrix-demo.sqlite
# In another terminal, after packaging:
INFOMATRIX_DB_PATH=/tmp/infomatrix-demo.sqlite dist/InfoMatrix.app/Contents/MacOS/InfoMatrix -infomatrix.cloudkit.enabled NO
```

This serves deterministic feeds and pages on loopback and creates a separate library. Keep the server running to exercise discovery, refresh and full-text capture. Normal app data uses the platform application data directory; see [storage](docs/data-model.md).

## Back up your library

Choose **资料库备份与恢复…** from the reader's more menu. Native file dialogs let you
save a JSON backup or select one to restore. Before asking for confirmation, InfoMatrix
restores the selected bytes in memory and displays the subscription, group and item counts. OPML remains available for subscription-only
interchange; a library backup also preserves saved content and reading state.

Restoration requires a **new, empty local library**, including settings and sync history.
Existing data is never overwritten or merged. Validation, inserts and search-index rebuilding
form one transaction. Corrupt, mismatched-version or invalid archives fail without partial
restoration. The portable format is limited to 64 MiB / 200,000 table rows and excludes
device caches, pending notifications and fetch logs. Backups are unencrypted local files.
See [backup format and guarantees](docs/data-model.md#portable-library-backups).

<img src="docs/assets/library-backup.png" width="420" alt="Native InfoMatrix library backup and restore controls">

## Architecture

```text
SwiftUI ── detached native calls ──┐
                                 ├── C ABI / JSON ── Rust core ── SQLite + FTS5
Flutter ── DB + network workers ──┘                       │
                                              bounded HTTP / feed parsing
Optional local HTTP API ─────────────────────────────────┘
```

| Directory | Responsibility |
| --- | --- |
| `core/crates` | Fetching, parsing, discovery, storage, sync replay, refresh and notification policy |
| `apps/apple` | Native Apple reader and optional CloudKit/local-notification adapters |
| `apps/flutter` | Windows, Linux and Android reader, worker-isolate FFI bridge |
| `tooling/scripts` | Version checks, builds, packaging and release verification |
| `packages/npm` | Checksummed desktop downloader and launcher |
| `docs` | Contracts, design decisions, real screenshots and validation evidence |

The optional HTTP server is a debugging/integration surface. Desktop and mobile apps call the Rust library directly. [Architecture details](docs/architecture.md) · [API](docs/api-contracts.md) · [Sync semantics](docs/sync.md)

## Contributing and security

[CONTRIBUTING.md](CONTRIBUTING.md) describes checks and boundaries. Report vulnerabilities using [SECURITY.md](SECURITY.md). Known limitations and the modernization audit are in [docs/modernization.md](docs/modernization.md).

[MIT License](LICENSE).
