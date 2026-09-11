# Contributing

Keep parsing, networking, persistence and domain mutations in Rust. Keep platform presentation, permissions and lifecycle in the shells. Preserve existing user data when changing the schema; add regressions for migrations, identity and state transitions.

## Toolchains

- Rust 1.97.0 through rustup; workspace `Cargo.lock` is committed.
- Flutter 3.44.8 / Dart 3.12.2; `pubspec.lock` is committed. Windows builds require Visual Studio C++ desktop tools. Linux builds require clang, CMake, Ninja, pkg-config and GTK 3 development headers.
- Full Xcode 26.3 + XcodeGen for Apple; use `DEVELOPER_DIR` rather than changing another user's global setup.
- Android SDK platform 36, build-tools 35.0.0 and 36.0.0, NDK 28.2.13676358, Java 17. The older build-tools are also needed by Flutter plugins. Set `ANDROID_HOME` to your SDK directory.
- Python 3.10+ for packaging helpers; Node 22+ and npm for the desktop launcher.

## Checks

```bash
python3 tooling/scripts/version.py
python3 -m unittest discover -s tooling/tests -v
(cd core && cargo fmt --all --check && cargo clippy --locked --workspace --all-targets -- -D warnings && cargo test --locked --workspace)
(cd core && cargo build --locked -p ffi_bridge)
python3 tooling/scripts/smoke_core.py
(cd packages/npm && npm ci && npm test && npm pack --dry-run)
(cd apps/flutter && flutter pub get --enforce-lockfile && dart format --output=none --set-exit-if-changed lib test integration_test && flutter analyze && flutter test)
```

The native smoke test starts a loopback fixture server and uses a temporary database. It exercises subscription, colliding feed GUIDs, search, note changes, content retention, and durable refresh failure. Flutter's FFI test also holds a network response open while making a database request to catch UI-worker serialization regressions. Set `INFOMATRIX_FFI_LIB_PATH` for a library outside the default debug output path.

For Apple:

```bash
tooling/scripts/build_apple_xcframework.sh
(cd apps/apple && swift test --disable-sandbox)
INFOMATRIX_APPLE_CORE_READY=1 tooling/scripts/package_macos_release.sh
INFOMATRIX_APPLE_CORE_READY=1 tooling/scripts/package_ios_release.sh
```

Use `INFOMATRIX_APPLE_CORE_READY=1` only after building the XCFramework from the same source revision. Rebuild it whenever Rust changes. Shared packaging output directories are not safe for concurrent packaging invocations.

For an end-to-end local gate, run `tooling/scripts/release_check.sh`. Only supported host checks run; the script does not publish anything. Use [release instructions](docs/release.md) for full platform packages.

## Evidence and review

Add focused tests for meaningful behavior, not implementation mirrors. Show a screenshot from the actual app when a visual change needs review. Use fixture content and an isolated database. State separately what was compiled, launched, signed, notarized and published.

Update `VERSION`, then run `python3 tooling/scripts/version.py --write` to align all package versions. Commit lockfile changes with dependency updates. Run `actionlint .github/workflows/*.yml` and `shellcheck tooling/scripts/*.sh` when changing automation. Online Homebrew audit needs `HOMEBREW_GITHUB_API_TOKEN` in CI to avoid anonymous GitHub API limits.
