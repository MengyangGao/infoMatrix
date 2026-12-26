# Modernization audit — 0.2.0 (unreleased)

Validated locally on **2026-09-12**. Baseline: `49a1329`; full Git history and maintained source were inspected before changes. This work preserves the Rust/SwiftUI/Flutter direction and the existing library model.

## Confirmed starting problems

- Feed item IDs hashed a GUID without a source boundary, so two subscriptions could overwrite each other. Empty GUIDs and JSON text fingerprints also had edge cases.
- Opening storage reran migration/backfill work on each native request. A deleted migrated entry could reappear; full-text content could be overwritten on the next feed refresh.
- Swift and Flutter invoked blocking C calls from async-facing methods. Flutter's native smoke test could silently pass without loading a library. Android default paths depended on desktop-style environment variables.
- Failed FFI refreshes returned before recording scheduling/backoff. Shared HTTP/FFI logic had drifted; due batches stopped after one failing feed.
- CloudKit events were passed through invalid Swift JSONSerialization input. Local writes and journal writes were not always atomic; replay lacked durable receipts and conflict ordering.
- Versions disagreed across Rust, Apple, Flutter/MSIX and npm. npm CI required a missing lockfile; tag-triggered npm publishing could race native artifacts. Online cask audit hit anonymous GitHub API limits.
- The inspected historical release did build all platform packages successfully; only its cask update failed. Main already contained a partial ordering fix for that failure. This audit does **not** claim that previous versions never built.

## Changes

**Core:** source-scoped article identity with legacy-ID preservation; versioned transactional migration; WAL; full-text origin retention; bounded HTTP bodies and proper MIME/content handling; CJK search fallback; shared refresh/notification orchestration with persisted failures and continuation.

**Local data and sync:** transactional mutations/journaling; note update/delete APIs; replay receipts, deterministic domain versions and idempotent deletion; unresolved events remain retryable. Swift now encodes event arrays through JSONEncoder. CloudKit paging/save-result checks are improved, with explicit remaining limits below.

**Apps:** detached Apple native calls and two persistent Flutter workers; explicit library-load failure; Android Application Support paths; request-generation guards; editable notes, clearer success/error state, better mobile navigation, readable macOS columns, and full-screen iPhone launch configuration. Reader HTML has a CSP, disabled JavaScript and opt-in remote images.

**Engineering:** one VERSION source, committed lockfiles and current tested toolchains; removed empty Rust crates, no-op push abstractions, duplicate Flutter iOS scaffold, obsolete task plan and old screenshot; added real captures and reproducible native tests. Packaging builds optimized JNI libraries, checks signatures/alignment, and emits source/signing/hash manifests. npm extraction is bounded and staged. Release automation builds a draft, validates every artifact, waits for publication before npm, and produces a cask update for separate review.

## Executed checks

| Check | Result |
| --- | --- |
| Rust workspace | **119 passed** (baseline 107); fmt + Clippy clean |
| Real C ABI / loopback fixtures | **4 scenarios passed**: note lifecycle, cross-feed GUID isolation, full-text + 304 retention, failed due-refresh continuation |
| Swift shell/native bridge | **34 total: 33 passed, 1 explicitly skipped, 0 failures** |
| Flutter analysis + host tests | Clean analysis, **13 passed**, including real FFI and concurrent network/database regression |
| Android device integration | **1 passed** using packaged JNI libraries, writable app data and persisted state after worker restart |
| npm | **12 passed**, clean `npm ci`, package dry run, real macOS ZIP installed into a temporary directory and signature verified |
| Packaging contracts | **5 passed**, including Linux tar.gz inclusion and corrupt/incomplete artifact rejection |
| Workflow/scripts | actionlint, shellcheck and version consistency passed |
| Dependency advisories | No known Rust/npm vulnerabilities at scan time; transitive `fxhash` remains flagged unmaintained |

The skipped Swift test is an opt-in external-feed smoke. Local native integration is **not** skipped. No fabricated benchmark, performance gain or sync success is inferred from test counts. Machine-readable results: [local checks](validation/local-checks.json), [C ABI scenarios](validation/core-smoke.json).

## App and package evidence

- **macOS:** built a universal app, ZIP and DMG; ad-hoc signature integrity passed. Launched the packaged app with an isolated library, selected entries, edited/saved a note and searched Chinese text. Gatekeeper rejection for an unnotarized ad-hoc package is expected and is not reported as notarization success.
- **iOS:** built the simulator package, installed and launched it on iOS 26.3. Verified full-screen layout, list/detail navigation, wrapped titles and note editor controls. Screenshots come from that simulator.
- **Android:** built release APK and AAB with all three JNI ABIs. APK signature and 16 KiB ZIP alignment passed. The release app cold-launched on API 36; a separate device test verified the real native persistence path. These are development-signed packages.
- **Windows/Linux:** native GitHub Actions builds, Flutter analysis/tests (including the real FFI bridge) and ZIP/DEB/tar.gz packaging passed. This Mac did not run Windows/Linux GUI or clean-machine installation checks.

Test libraries contain synthetic loopback feeds and personal-demo notes, not private user data. Screenshots are real app captures. Generated binaries stay in ignored `dist/releases`; each package directory includes hashes and source/signing metadata.

## Remaining work and honest limits

1. Perform Windows/Linux GUI and clean-machine install checks. Native CI builds, FFI tests and packaging now pass; those are distinct from exercising the installed GUI.
2. Validate Developer ID/notarization, iOS device provisioning/iCloud containers, Android release keys, and optional MSIX/store distribution. No account credentials or publishing were used here.
3. Exercise CloudKit across real accounts/devices and offline histories. Conflict handling is coarse last-write-wins; clock skew and simultaneous note edits remain limits. Full journal downloads and retained receipt/event history need compaction/change-token work at scale.
4. Add native Flutter notifications and a non-Apple sync adapter only if product needs justify them. Mobile background work remains OS-limited.
5. Profile large libraries; CJK fallback scans, growing audit tables and large shell view/storage files remain maintenance debt. SQLite is not encrypted, and OPML is not a complete library backup.
6. Follow upstream removal of the unmaintained `fxhash` dependency. Advisory scans are time-bounded evidence, not a security guarantee.

## Published code and remote validation

The modernization was pushed to `main` with the owner's authorization. [The complete CI run](https://github.com/MengyangGao/infoMatrix/actions/runs/34632686162) passed all seven jobs: contracts/npm, Rust, Apple macOS/iOS packaging, Android APK/AAB packaging, Linux, Windows and Homebrew audit.

The first remote run found that a new Homebrew tap did not contain a `Casks` directory. The workflow now creates it before copying the cask, and the online audit passed. Native platform builds and real FFI tests passed on Windows and Linux as well as the locally tested targets.

The recorded passing application/CI revision is `c5ee2b3`; a subsequent documentation-only commit records these results without changing application source. No public release, npm publish, signed store submission or cask version update was performed. The existing cask still refers to the previously published release.


## Portable library backups — 0.3.0 development snapshot

Added a versioned JSON library archive, implemented in Rust and exposed through native file
dialogs in SwiftUI and Flutter. The workflow covers saved content and reading state beyond
OPML subscriptions, with explicit empty-library restoration and corruption/version checks.
These results describe the development build before the December preview. See [the preview checks](preview-validation.md) for later changes.

Current local checks: 122 Rust tests, 34 Swift tests (1 live-network test skipped), 14
Flutter tests, 12 npm tests and 5 packaging contract tests passed. Native C ABI smoke verifies
feed/full-text/search restoration. The Android API 36 device test verifies backup restore,
starred state, Chinese search and rejection of a second restore. Apple universal XCFramework,
macOS ad-hoc ZIP/DMG, iOS simulator package and Android preview APK/AAB builds passed.

The macOS file dialog exported a real demo library, and attempting to restore into that
populated library showed the expected refusal. The committed backup screenshot is a native
capture. Flutter dialog save/cancel/restore flows are widget-tested; native platform picker
interaction was manually checked on macOS only. CloudKit and physical devices are outside
this iteration's validation. [Machine-readable checks](validation/backup-iteration.json).
