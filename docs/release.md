# Building and releasing InfoMatrix

Local packaging never uploads. The GitHub workflow builds and validates a **draft**; publishing it is a separate owner action. The [0.3.0 preview](downloads.md) uses the tested artifacts of a single CI revision. Preview tags use the `preview-` prefix so they can be distributed separately from stable `v*` builds and npm publishing. CI used no production signing identities. The Android direct-download APK was signed separately on the owner’s Mac, without uploading the key.

## One version

Edit `VERSION`, run `python3 tooling/scripts/version.py --write`, and commit the synchronized Rust, Flutter, Apple and npm files. `version.py` fails when they disagree. The default build number is derived from the version; `INFOMATRIX_BUILD_NUMBER` can be a positive CI/store build number. An `INFOMATRIX_VERSION` override must match `VERSION`.

Use the pinned Rust and Flutter versions and committed lockfiles. Run the checks in [CONTRIBUTING](../CONTRIBUTING.md). Do not run packaging scripts concurrently against the same checkout: they own staging/output directories.

## Local packages

Run from the repository root on the relevant host:

| Host | Command | Output under `dist/releases` |
| --- | --- | --- |
| macOS | `tooling/scripts/package_macos_release.sh` | `macos/InfoMatrix-macos.zip` and `.dmg` |
| macOS + iOS SDK | `tooling/scripts/package_ios_release.sh` | `ios/InfoMatrix-iOS-simulator.zip` |
| Windows + Git Bash | `tooling/scripts/package_flutter_windows_release.sh` | `windows/InfoMatrix-windows-x64.zip` |
| Ubuntu 24.04 x64 | `tooling/scripts/package_flutter_linux_release.sh` | `linux/InfoMatrix-linux-x64.deb` and `.tar.gz` |
| Android SDK + NDK | `INFOMATRIX_ANDROID_ALLOW_DEBUG_SIGNING=1 tooling/scripts/package_flutter_android_release.sh` | `android/InfoMatrix-android-preview.apk` and `.aab` |

Android stages release Rust libraries for arm64, armv7 and x64, API 24+, with 16 KiB ELF alignment. Java 17, platform 36, build-tools 35/36 and NDK 28.2.13676358 are required. Release signing uses the ignored `apps/flutter/android/key.properties`; see its example. With that file, ordinary APK/AAB names replace the preview suffix. Debug keys are for testing, not stable distribution.

Windows ZIP is the baseline artifact. `INFOMATRIX_BUILD_MSIX=1` additionally builds MSIX; configuring publisher identity and certificate trust is separate. Linux tar.gz is portable packaging, not a statically linked bundle: it retains GTK/glibc dependencies. The DEB targets Ubuntu 24.04's glibc 2.39/t64 libraries.

Apple packaging builds a five-slice Rust XCFramework: macOS arm64/x64, iOS arm64, and iOS simulator arm64/x64. After building it once, `INFOMATRIX_APPLE_CORE_READY=1` avoids rebuilding it for each shell. Never use that switch after a Rust change without rebuilding first.

The macOS bundle is `dist/InfoMatrix.app`. The iOS simulator app is under `.derivedData/ios-release/Build/Products/Release-iphonesimulator/InfoMatrix-iOS.app`; install it with `xcrun simctl install <device> <app>`. A simulator ZIP cannot run on physical devices.

## Signing

Without signing configuration, macOS packaging strips CloudKit entitlements and applies an ad-hoc signature. Signature integrity can pass while Gatekeeper rejects the unnotarized app. That is a local preview, not successful public distribution.

For notarized macOS builds set `INFOMATRIX_MACOS_SIGNING_IDENTITY` and `INFOMATRIX_MACOS_NOTARIZE=1`, plus either `INFOMATRIX_MACOS_NOTARY_PROFILE` or the Apple ID/password/team variables used by the script. `INFOMATRIX_REQUIRE_SIGNED_RELEASE=1` and `INFOMATRIX_REQUIRE_NOTARIZED_RELEASE=1` make missing requirements fatal. Notarization covers the app and DMG.

For iOS device export set `INFOMATRIX_IOS_DEVICE_RELEASE=1`, `INFOMATRIX_IOS_TEAM_ID`, `INFOMATRIX_IOS_EXPORT_METHOD` and matching provisioning. A custom `INFOMATRIX_IOS_EXPORT_OPTIONS_PLIST` is supported. This is independent of macOS credentials. The owner's iCloud container and privacy declarations need validation in the intended distribution account.

The release workflow imports optional Apple P12/profile secrets using `ci_apple_signing.sh`, and Android secrets using `ci_android_signing.py`. These helpers run only on GitHub-hosted temporary runner storage, reject partial credentials, and clean up. No secrets were used to validate this branch.

## Manifests and draft gate

Each platform writes `InfoMatrix-<platform>.SHA256SUMS` and `.manifest.json` with version, build number, Git revision, dirty status, source fingerprint, signing state, and artifact sizes/hashes. Linux's prefix includes `-x64`, Windows likewise, and iOS uses `InfoMatrix-iOS`.

```bash
# Validate only artifacts built locally; no network mutation:
python3 tooling/scripts/prepare_release.py --platforms macos ios android
```

The all-platform gate requires macOS/Windows/Linux desktop archives, an Android APK and an iOS simulator/IPA artifact. It rejects missing or changed files, empty packages, incorrect byte counts, duplicate platform records, unsafe names, inconsistent build numbers or revisions, version mismatches and disagreeing checksum files. Draft creation also requires the checked-out Git revision. Unit fixtures test these contracts; they are not substitutes for native platform builds.

`release.yml` runs checks, builds platform jobs, downloads their artifacts, validates them and creates/updates a draft from the exact `v<VERSION>` tag. It refuses to overwrite an already published release. Manual runs without `create_draft` only retain Actions artifacts.

A stable notarized macOS manifest produces an attached `InfoMatrix-homebrew.rb` update. Review and commit that cask separately after publication. The workflow no longer pushes changes into `main` or depends on repository permission to create an automatic pull request. The unversioned cask continues to track the stable channel.

The same repository also serves a preview tap. For a preview tagged `preview-X.Y.Z-N`, update `Casks/infomatrix@preview.rb` to version `X.Y.Z,N`. Set its checksum to the SHA-256 of the public macOS ZIP after verifying the release manifest. The separate Homebrew workflow installs from the public tap in a fresh macOS job, verifies the signature, version, icon, privacy manifest and CPU slices, and uninstalls the preview. A successful check does not certify Gatekeeper acceptance. Never remove quarantine as part of installation.

## npm publication

`npm-publish.yml` runs after a non-prerelease GitHub Release is **published**, not when its tag first appears. It checks the version, downloads and validates the three published desktop artifact sets, runs npm tests, and publishes with provenance. Configure npm trusted publishing or `NPM_TOKEN` in the owner's account. An existing npm version is not overwritten.

The CLI downloads on first launch, not during npm installation. It verifies SHA256 before bounded extraction and swaps an owned installation only after validation. It does not strip macOS quarantine or bypass Gatekeeper. `--help` and `--version` never download.

## Before publishing

Review the draft's manifests and actual app behavior on each target. Verify macOS notarization, iOS provisioning, Android release key and any Windows signing separately. Check clean-machine installs, migration of a backup copy, and permission/account flows. The cross-platform CI workflow has passed. Draft release creation, signing and package publication still require separate validation; [the report](modernization.md) records these boundaries.

## Local Android release key

The direct-download APK is a separate channel from the disposable CI preview. Keep the release key and password outside the repository and CI. For future direct downloads, sign the reviewed APK locally with Android Build Tools, preserving the package identifier and increasing the version code. Verify the same certificate fingerprint as in [the download guide](downloads.md). Never publish a differently signed file as an in-place upgrade.

```bash
# Set ANDROID_RELEASE_KEY to the owner's local PKCS12 path. Enter the password at the prompt.
apksigner sign --ks "$ANDROID_RELEASE_KEY" --ks-type PKCS12 --ks-key-alias infomatrix \
  --out InfoMatrix-android-release.apk InfoMatrix-android-preview.apk
apksigner verify --verbose --print-certs InfoMatrix-android-release.apk
zipalign -c -P 16 4 InfoMatrix-android-release.apk
```

Keep a separate checksum list for the new file. The original CI manifest describes the development-signed preview only.

## Microsoft Store submission

The [MSIX workflow](https://github.com/MengyangGao/infoMatrix/actions/workflows/store-msix.yml) uses the public Windows ZIP for the 0.3.0 preview, pinned by SHA-256. It keeps the installed application files separate from the portable ZIP distribution. For a later build, update the package version, ZIP URL, digest and expected identity version together.

1. Register the appropriate developer account in [Partner Center](https://learn.microsoft.com/en-us/windows/apps/publish/partner-center/open-a-developer-account) and reserve the product name.
2. Use the exact package name, publisher string including `CN=`, publisher display name and reserved product name. These values are public package metadata. Never enter account passwords, tokens or signing keys into workflow inputs.
3. Run the workflow manually. With all three identity fields blank, the job uses a test identity, validates the generated package and skips upload. With the registered identity, the MSIX is available as a build artifact for seven days.
4. Review the manifest and prepare the listing, privacy policy, screenshots and desktop permissions declaration. The workflow does not submit the package to Microsoft. [The Store signs accepted MSIX packages](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/code-signing-options). The downloadable Windows ZIP remains unsigned.

[Windows packaging check](https://github.com/MengyangGao/infoMatrix/actions/runs/51893654211) used a test identity and intentionally did not publish an artifact. It did not register an application or sign an installer.
