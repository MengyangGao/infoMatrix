# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.3.0] - 2026-12-26 · Preview

### Added
- Export subscriptions, notes, captures, groups, reading state and sync history as a portable JSON library.
- Trial-restore the file in memory, review counts, then confirm before writing to an empty library. A cancel never writes to the target.
- Start a note or restore a backup from an empty reader, and clear searches with no results.

### Fixed
- Preserve previously captured text on legacy migration when the body timestamp differs from the feed source. Recover older table layouts by mapping columns by name.
- Include icons and privacy manifests in both Apple app bundles and fail packaging if required resources are missing.
- Check Git revision, build number, artifact length and checksum across platform packages. Launch freshly extracted desktop packages with an isolated database in CI.

This preview includes the earlier unpublished 0.2.0 changes. Read the [installation and migration guide](docs/downloads.md) before upgrading.

## [0.2.0] - Unreleased

### Changed
- Consolidated shared refresh/notification behavior and removed no-op Rust crates and the duplicate Flutter iOS scaffold.
- Moved blocking native calls off Apple/Flutter UI execution; added stale-response guards and editable notes.
- Aligned versions and locked Rust/Flutter/npm dependencies; rebuilt native packaging and draft-first release workflows.
- Replaced tag-racing npm publication and automatic main-branch cask pushes with validated post-publication steps.

### Fixed
- Feed GUID collisions, repeated migration backfill, content loss after full-text capture, CJK search gaps, and missing refresh failure/backoff persistence.
- Atomic sync journal writes, replay deduplication/deletion, and Swift event JSON encoding.
- Android database paths, mandatory FFI smoke tests, iPhone launch-screen/fullscreen behavior, and macOS selection/layout.
- Bounded downloads and archive extraction, staged npm installation, missing package lockfile, and incomplete Linux checksum manifests.

See [the validation report](docs/modernization.md) for measured results and remaining platform/signing limitations. This revision has not been released.

## [0.1.5] - 2026-06-22

### Added
- New `@mengyanggao/infomatrix` npm package that downloads, verifies, and launches the correct release artifact for macOS, Linux, and Windows.
- Android release artifacts (`apk` and `aab`) are now published alongside tagged GitHub Releases.
- Linux portable archive (`InfoMatrix-linux-x64.tar.gz`) for use outside the `.deb` package.
- GitHub Actions cask audit job and `cargo check --locked` CI gate.
- Unit tests for shared API URL helpers and subscription input fallback behavior.

### Changed
- Split release workflow into `publish` and `update-cask` jobs so the cask is updated from the default branch after assets are uploaded.
- Cask `livecheck` now tracks the latest GitHub release and declares `depends_on macos: :sonoma`.
- Expanded Cask `zap` cleanup paths and removed the inaccurate `auto_updates` stanza.

### Fixed
- Swift test suite: selection no longer overwritten when marking an item read refreshes the visible list.
- Removed obsolete `aurora_core_*` fallback symbols from the Flutter shell.
- Apple shell uses async-safe refresh path (`refreshVisibleItemsPreservingSelection`) for read-state transitions.
- npm package no longer downloads the native binary during install; the launcher fetches it on first run.

### Security
- npm downloader verifies SHA256 checksums before extracting downloaded release artifacts.
- macOS quarantine attribute is stripped after npm download so Gatekeeper uses the normal app-translocation path rather than a blocked quarantined bundle.

## [0.1.4] - 2026-05-28

### Added
- Cross-platform release pipeline for macOS, Windows, Linux, and iOS.
- Homebrew Cask distribution support.
- GitHub Actions CI with Rust, Flutter, and Apple shell test gates.
- CloudKit sync with device origin filtering and automatic retry.
- Background feed refresh with deterministic fetch behavior.
- Full-text extraction for article detail view.
- Per-feed notification settings with quiet hours and digest delivery.
- OPML import/export for subscription portability.
- Read-it-later and memo composer workflows.

### Changed
- Replaced per-call Tokio runtime creation in FFI bridge with a global shared runtime.
- Updated Linux `.deb` maintainer to project author.

### Fixed
- Fixed race condition in Apple Shell item selection that could overwrite detail with stale data.
- Eliminated unsafe raw pointer in `SyncEventSuppressionGuard` by using lifetime-bound references.
- Hardened HTTP server to bind loopback by default and require API token for remote access.
- Fixed `entries?kind=` API contract to correctly filter by entry type.

### Security
- Local HTTP server now rejects non-loopback binds unless explicitly allowed and token-protected.
- Homebrew Cask now uses version-pinned URL with SHA256 checksum verification.

## [0.1.0] - 2026-04-02

### Added
- Initial release of InfoMatrix local-first RSS reader.
- RSS, Atom, and JSON feed discovery and parsing.
- Three-pane macOS reader shell (SwiftUI).
- Flutter shell for Windows, Linux, and Android.
- SQLite-backed persistence with FTS5 search index.
- Feed grouping and smart scopes (unread, starred, later, notes, archive).
