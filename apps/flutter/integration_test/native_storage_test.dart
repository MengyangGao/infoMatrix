import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:infomatrix_shell/core/ffi_reader_backend.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('bundled native library persists a note across worker restarts',
      (tester) async {
    final defaults = FfiReaderBackend();
    final support = await getApplicationSupportDirectory();
    try {
      expect((await defaults.health()).status, 'ok');
      if (Platform.isAndroid) {
        expect(await defaults.defaultDbPath(), '${support.path}/infomatrix.db');
      }
    } finally {
      await defaults.close();
    }

    final directory = await Directory(support.path).createTemp('native-test-');
    final db = '${directory.path}/test.sqlite';
    var backend = FfiReaderBackend(dbPath: db);
    try {
      final note = await backend.createEntry(
          title: 'Device note',
          kind: 'note',
          sourceKind: 'manual',
          contentText: 'Stored in the packaged Rust core');
      await backend.updateNote(note.id, 'Edited on device', '离线笔记\n第二行');
      await backend.patchItemState(note, isStarred: true);
      await backend.close();
      backend = FfiReaderBackend(dbPath: db);
      final rows = await backend.listAllItems(searchQuery: '笔记');
      expect(rows.single.title, 'Edited on device');
      expect(rows.single.isStarred, isTrue);
      final backup = await backend.exportLibraryBackup();
      final restored =
          FfiReaderBackend(dbPath: '${directory.path}/restored.sqlite');
      try {
        expect((await restored.restoreLibraryBackup(backup)).entries, 1);
        final copied = (await restored.listAllItems(searchQuery: '笔记')).single;
        expect(copied.isStarred, isTrue);
        expect((await restored.itemDetail(copied.id)).contentText, '离线笔记\n第二行');
        await expectLater(
            restored.restoreLibraryBackup(backup), throwsA(anything));
        expect(await restored.listAllItems(), hasLength(1));
      } finally {
        await restored.close();
      }
      await backend.deleteEntry(note.id);
      expect(await backend.listAllItems(), isEmpty);
    } finally {
      await backend.close();
      await directory.delete(recursive: true);
    }
  });
}
