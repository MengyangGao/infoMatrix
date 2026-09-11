part of 'ffi_reader_backend.dart';

class _InfoMatrixFfiBindings {
  _InfoMatrixFfiBindings({String? explicitLibPath})
      : _library = _openLibrary(explicitLibPath) {
    _free = _lookupFreeString();
  }

  final DynamicLibrary _library;
  late final _DartFreeString _free;

  Map<String, dynamic> callNoInput(String symbol) {
    final fn = _library.lookupFunction<_NativeNoInput, _DartNoInput>(symbol);
    final responsePtr = fn();
    return _decodeEnvelope(responsePtr);
  }

  Map<String, dynamic> callWithInput(
      String symbol, Map<String, dynamic> payload) {
    final fn =
        _library.lookupFunction<_NativeJsonInput, _DartJsonInput>(symbol);
    final inputPtr = jsonEncode(payload).toNativeUtf8();
    try {
      final responsePtr = fn(inputPtr);
      return _decodeEnvelope(responsePtr);
    } finally {
      calloc.free(inputPtr);
    }
  }

  Map<String, dynamic> _decodeEnvelope(Pointer<Utf8> responsePtr) {
    if (responsePtr == nullptr) {
      throw ReaderBackendException('Rust core returned an empty response');
    }
    try {
      final jsonText = responsePtr.toDartString();
      final Map<String, dynamic> envelope =
          jsonDecode(jsonText) as Map<String, dynamic>;
      final ok = envelope['ok'] == true;
      if (!ok) {
        final message =
            envelope['error']?.toString() ?? 'Unknown Rust FFI error';
        throw ReaderBackendException(message);
      }

      final dynamic data = envelope['data'];
      if (data is Map<String, dynamic>) {
        return data;
      }
      if (data is List<dynamic>) {
        return <String, dynamic>{'_list': data};
      }
      return <String, dynamic>{'_value': data};
    } finally {
      _free(responsePtr);
    }
  }

  _DartFreeString _lookupFreeString() {
    return _library.lookupFunction<_NativeFreeString, _DartFreeString>(
      'infomatrix_core_free_string',
    );
  }

  static DynamicLibrary _openLibrary(String? explicitLibPath) {
    final candidates = <String>[];

    final configured =
        explicitLibPath ?? Platform.environment['INFOMATRIX_FFI_LIB_PATH'];
    if (configured != null && configured.isNotEmpty) {
      try {
        return DynamicLibrary.open(configured);
      } catch (error) {
        throw ReaderBackendException(
            'Cannot load the configured Rust core: $error');
      }
    }

    final fileName = switch (Platform.operatingSystem) {
      'macos' => 'libffi_bridge.dylib',
      'linux' => 'libffi_bridge.so',
      'windows' => 'ffi_bridge.dll',
      'android' => 'libffi_bridge.so',
      _ => throw ReaderBackendException(
          'Unsupported platform for FFI: ${Platform.operatingSystem}'),
    };

    final executable = File(Platform.resolvedExecutable);
    final executableDir = executable.parent.path;
    final executableParent = executable.parent.parent.path;
    final cwd = Directory.current.path;
    candidates.add('$executableDir/$fileName');
    candidates.add('$executableDir/lib/$fileName');
    candidates.add('$executableParent/$fileName');
    candidates.add('$executableParent/Frameworks/$fileName');
    if (!const bool.fromEnvironment('dart.vm.product')) {
      candidates.add('$cwd/core/target/debug/$fileName');
      candidates.add('$cwd/core/target/release/$fileName');
      candidates.add('$cwd/../core/target/debug/$fileName');
      candidates.add('$cwd/../core/target/release/$fileName');
      candidates.add('$cwd/../../core/target/debug/$fileName');
      candidates.add('$cwd/../../core/target/release/$fileName');
      candidates.add('$cwd/$fileName');
    }
    if (Platform.isAndroid) candidates.add(fileName);

    for (final path in candidates) {
      try {
        return DynamicLibrary.open(path);
      } catch (_) {
        // Try next path.
      }
    }

    throw ReaderBackendException(
      'Unable to load Rust core library. Tried: ${candidates.join(', ')}',
    );
  }
}
