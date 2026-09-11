# Flutter reader

Windows, Linux and Android shell for InfoMatrix's Rust core. The macOS target is a development harness; the main Apple app uses SwiftUI.

From the repository root, build a native debug library with `tooling/scripts/build_flutter_ffi.sh`. Then:

```bash
cd apps/flutter
flutter pub get --enforce-lockfile
flutter analyze
flutter test
```

FFI tests require a real core library and fail if missing. `INFOMATRIX_FFI_LIB_PATH` explicitly selects a library for development; an invalid override fails rather than falling back. Production loads bundled libraries first and does not search the current working directory. A database worker and a network worker keep blocking native calls off the UI isolate.

Android uses `path_provider` Application Support storage. Native device persistence can be tested after staging JNI libraries:

```bash
# From the repository root:
tooling/scripts/stage_flutter_android_ffi.sh --all
cd apps/flutter
flutter test integration_test/native_storage_test.dart -d <emulator-id>
```

This test uses an isolated temporary database, checks note editing/CJK search/flags, closes and reopens workers, and deletes only its own fixtures. It also checks the Android default storage path. It does not validate mobile background delivery or store signing.

For platform setup and release artifacts, use [CONTRIBUTING](../../CONTRIBUTING.md) and [release instructions](../../docs/release.md). Windows ZIP is the default; MSIX is optional. Android development packages use `-preview` names.
