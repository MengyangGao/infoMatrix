# InfoMatrix 0.3.0 preview checks

[Download and migration guide](downloads.md) · [Source revision](https://github.com/MengyangGao/infoMatrix/commit/43938802a050889277525d5dc15ed8d8cb70077d) · [Build 3000 test jobs](https://github.com/MengyangGao/infoMatrix/actions/runs/51890978561)

## What the checks cover

| Area | Evidence | Boundary |
| --- | --- | --- |
| Upgrade | Storage regression tests instantiate the schema shipped in 0.1.5, seed multilingual notes, subscriptions, groups, flags and captured article bodies, run migrations twice, then refresh. | Synthetic databases only. Legacy capture detection relies on different source/body update timestamps. |
| Backup | Fresh and incrementally upgraded schemas, different column order, isolated in-memory preview, full restore, search, rollback on corrupt input and refusal of occupied destinations. | Portable format v1, SQLite schema 5, at most 64 MiB and 200,000 rows. The checksum does not authenticate a file's origin. |
| Core | Temporary databases and a loopback HTTP server exercise native code with colliding feed GUIDs, HTTP 304, full-text retention, one failing source, and backup recovery. | Controlled content. Results do not predict every remote feed's availability. |
| Apple reader | The local Apple Silicon test run included 35 passing Swift tests with the optional live-feed test enabled. It exercised the C ABI, native service and submission handler against three public feeds. | Tests use temporary libraries. This does not test CloudKit or the system file picker on every device. |
| Flutter reader | Real FFI round trips and widget tests exercise preview counts, cancel, confirm and invalid input. | Widget tests use a replacement file picker. |
| Windows, Linux and macOS | CI extracts the exact desktop ZIP or tarball, starts the executable outside its own directory and checks a new SQLite library at a path with spaces and non-ASCII characters. The Linux and Windows jobs also run the bundled native library against fixture feeds. | A runner launch catches missing files and startup failures. It does not simulate a user's security policy or a full interactive session. |
| Mobile | The Android packaging job checks APK signature validity and alignment. An iOS simulator build is included for developers. | Separate local Android signing after CI. No physical-device iOS profile or store submission. |
| Distribution | The release check compares revision, build number, file size, SHA-256 and platform manifests. The Debian package and portable archive contain the same application executable, Rust core and Flutter libraries. | The Windows preview is unsigned. The macOS bundle has an ad-hoc signature and no Apple notarization. |

## Reproduction

From the source revision above, use the dependencies and commands in [CONTRIBUTING](../CONTRIBUTING.md). The following focused checks do not require an account.

```bash
python3 -m unittest discover -s tooling/tests -v
(cd core && cargo test --locked -p storage -p ffi_bridge)
(cd core && cargo build --locked -p ffi_bridge)
python3 tooling/scripts/smoke_core.py
```

On macOS, prepare the XCFramework as in [the release guide](release.md) before running Swift tests. The optional network test requests public feeds from Sam Altman, Mengyang Gao and Ruan Yifeng. It is disabled by default in CI.

```bash
cd apps/apple
INFOMATRIX_LIVE_SUBSCRIPTION_SMOKE=1 swift test --disable-sandbox
```

The standalone preview is intentionally separate from the stable release channel. The GitHub preview tag points to the tested binaries' source commit. Documentation updates on the default branch link to the release after the assets have been prepared.

### Package provenance

All five manifests report a clean checkout of the same revision with source fingerprint
`7eac5a6d75298289002f357b89186be633f511be175f79e82098ecc36feece65`. The local source check matched that fingerprint. Explicit line endings in `.gitattributes` keep the Flutter and packaging inputs consistent on Windows. The platform packages differ and each has its own checksum.

The macOS executable contains both arm64 and x86_64 slices. The download was checked with `codesign --verify --deep --strict`, `lipo -archs` and `hdiutil verify`. Both Apple packages include the compiled asset catalog and privacy manifest. These tests verify the packaged resources and integrity, without establishing notarization or store eligibility.


### Android direct distribution

The release-signed APK was produced locally from the verified 0.3.0 build 3000 preview using Google's apksig 8.13.2. All 77 payload entries were identical after excluding signature metadata. The APK is non-debuggable and has one release certificate. The published APK was downloaded without authentication and checked against the local file and the v2 and v3 signatures. This does not verify an upgrade from a differently signed build or a physical-device installation.
