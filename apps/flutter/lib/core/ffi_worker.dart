part of 'ffi_reader_backend.dart';

/// One worker owns native calls; network and SQLite work never block Flutter's UI isolate.
class _FfiWorker {
  _FfiWorker(this._libraryPath);
  final String? _libraryPath;
  Future<SendPort>? _port;
  bool _closed = false;

  Future<SendPort> _start() async {
    final ready = ReceivePort();
    try {
      await Isolate.spawn(_serve, (ready.sendPort, _libraryPath),
          debugName: 'InfoMatrix core');
      final response = await ready.first;
      if (response is SendPort) return response;
      throw ReaderBackendException(response.toString());
    } finally {
      ready.close();
    }
  }

  Future<Map<String, dynamic>> callNoInput(String symbol) =>
      _send(symbol, null);
  Future<Map<String, dynamic>> callWithInput(
          String symbol, Map<String, dynamic> payload) =>
      _send(symbol, payload);

  Future<Map<String, dynamic>> _send(
      String symbol, Map<String, dynamic>? payload) async {
    if (_closed) throw ReaderBackendException('Reader is closed');
    final port = await (_port ??= _start());
    if (_closed) throw ReaderBackendException('Reader is closed');
    final reply = ReceivePort();
    try {
      port.send((reply.sendPort, symbol, payload));
      final response = await reply.first as (bool, Object);
      if (!response.$1) throw ReaderBackendException(response.$2.toString());
      return Map<String, dynamic>.from(response.$2 as Map);
    } finally {
      reply.close();
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final started = _port;
    if (started == null) return;
    try {
      (await started).send(null);
    } on ReaderBackendException {
      /* The worker already exited after startup failure. */
    }
  }

  static void _serve((SendPort, String?) configuration) {
    final requests = ReceivePort();
    late final _InfoMatrixFfiBindings bindings;
    try {
      bindings = _InfoMatrixFfiBindings(explicitLibPath: configuration.$2);
    } catch (error) {
      configuration.$1.send(error.toString());
      requests.close();
      return;
    }
    configuration.$1.send(requests.sendPort);
    requests.listen((dynamic message) {
      if (message == null) {
        requests.close();
        return;
      }
      final request = message as (SendPort, String, Map<String, dynamic>?);
      try {
        final result = request.$3 == null
            ? bindings.callNoInput(request.$2)
            : bindings.callWithInput(request.$2, request.$3!);
        request.$1.send((true, result));
      } catch (error) {
        request.$1.send((false, error.toString()));
      }
    });
  }
}
