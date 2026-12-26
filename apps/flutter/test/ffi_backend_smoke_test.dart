import 'dart:async';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:infomatrix_shell/core/ffi_reader_backend.dart';

String libraryPath() {
  final override = Platform.environment['INFOMATRIX_FFI_LIB_PATH'];
  final file = Platform.isMacOS
      ? 'libffi_bridge.dylib'
      : Platform.isWindows
          ? 'ffi_bridge.dll'
          : 'libffi_bridge.so';
  final path = override ?? '../../core/target/debug/$file';
  if (!File(path).existsSync()) {
    throw StateError(
        'Build ffi_bridge first and set INFOMATRIX_FFI_LIB_PATH to the resulting library. Missing: $path');
  }
  return File(path).absolute.path;
}

void main() {
  test('real core persists editable notes and stays off the UI isolate',
      () async {
    final directory = await Directory.systemTemp.createTemp('infomatrix-dart-');
    final backend = FfiReaderBackend(
        dbPath: '${directory.path}/test.sqlite',
        explicitLibPath: libraryPath());
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final requestStarted = Completer<void>();
    final releaseResponse = Completer<void>();
    var ticks = 0;
    final timer =
        Timer.periodic(const Duration(milliseconds: 10), (_) => ticks++);
    server.listen((request) async {
      if (!requestStarted.isCompleted) requestStarted.complete();
      await releaseResponse.future;
      await Future<void>.delayed(const Duration(milliseconds: 150));
      request.response.headers.contentType =
          ContentType('application', 'rss+xml');
      request.response.write(
          '<rss version="2.0"><channel><title>Loopback</title><link>http://127.0.0.1:${server.port}</link><description>Fixture</description><item><guid>1</guid><title>Worker response</title></item></channel></rss>');
      await request.response.close();
    });
    try {
      expect((await backend.health()).status, 'ok');
      final note = await backend.createEntry(
          title: 'Draft',
          kind: 'note',
          sourceKind: 'manual',
          contentText: 'Original');
      await backend.patchItemState(note, isStarred: true);
      final edited = await backend.updateNote(
          note.id, 'Local notes', '保留换行\n  indentation');
      expect(edited.isStarred, isTrue);
      expect(edited.contentText, '保留换行\n  indentation');
      expect((await backend.listAllItems(searchQuery: '换行')).length, 1);
      final backup = await backend.exportLibraryBackup();
      final restored = FfiReaderBackend(
          dbPath: '${directory.path}/restored.sqlite',
          explicitLibPath: libraryPath());
      try {
        expect((await restored.previewLibraryBackup(backup)).entries, 1);
        expect(await restored.listAllItems(), isEmpty);
        await expectLater(restored.previewLibraryBackup('not JSON'),
            throwsA(isA<Exception>()));
        expect((await restored.restoreLibraryBackup(backup)).entries, 1);
        final copied = (await restored.listAllItems(searchQuery: '换行')).single;
        expect(copied.isStarred, isTrue);
        expect((await restored.itemDetail(copied.id)).contentText,
            '保留换行\n  indentation');
        await expectLater(
            restored.restoreLibraryBackup(backup), throwsA(isA<Exception>()));
        expect(await restored.listAllItems(), hasLength(1));
      } finally {
        await restored.close();
      }
      await backend.deleteEntry(note.id);
      expect(await backend.listAllItems(kind: 'note'), isEmpty);
      ticks = 0;
      final fetching =
          backend.subscribeInput('http://127.0.0.1:${server.port}/feed.xml');
      await requestStarted.future.timeout(const Duration(seconds: 5));
      expect(await backend.listAllItems().timeout(const Duration(seconds: 5)),
          isEmpty);
      releaseResponse.complete();
      final feed = await fetching;
      expect(ticks, greaterThan(3),
          reason:
              'The Dart event loop must remain responsive while Rust fetches');
      expect((await backend.listItems(feed.feedId)).single.title,
          'Worker response');
    } finally {
      if (!releaseResponse.isCompleted) releaseResponse.complete();
      timer.cancel();
      await backend.close();
      await server.close(force: true);
      await directory.delete(recursive: true);
    }
  });

  test('an explicit invalid library does not silently load a different core',
      () async {
    final backend =
        FfiReaderBackend(explicitLibPath: '/missing/infomatrix/core');
    try {
      await expectLater(backend.health(), throwsA(isA<Exception>()));
    } finally {
      await backend.close();
    }
  });
}
