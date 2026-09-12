import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

const maxBackupBytes = 64 * 1024 * 1024;

abstract class LibraryBackupFiles {
  Future<bool> save(String archive);
  Future<String?> pick();
}

/// Platform dialogs handle file access; Rust remains responsible for archive validation.
class NativeLibraryBackupFiles implements LibraryBackupFiles {
  const NativeLibraryBackupFiles();

  @override
  Future<bool> save(String archive) async {
    final bytes = await compute(_encodeBackup, archive);
    final day = DateTime.now().toIso8601String().substring(0, 10);
    final uri = await FilePicker.saveFile(
        fileName: 'InfoMatrix-Library-$day.json',
        bytes: bytes,
        mimeType: 'application/json',
        dialogTitle: '保存资料库备份');
    return uri != null;
  }

  @override
  Future<String?> pick() async {
    final selected = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['json'],
        dialogTitle: '选择资料库备份');
    if (selected == null) return null;
    final file = selected.xFile;
    if (await file.length() > maxBackupBytes) {
      throw const FormatException('备份文件超过 64 MiB 限制');
    }
    final data = BytesBuilder(copy: false);
    await for (final chunk in file.openRead()) {
      if (data.length + chunk.length > maxBackupBytes) {
        throw const FormatException('备份文件超过 64 MiB 限制');
      }
      data.add(chunk);
    }
    return compute(_decodeBackup, data.takeBytes());
  }
}

Uint8List _encodeBackup(String value) {
  final bytes = utf8.encode(value);
  if (bytes.length > maxBackupBytes) {
    throw const FormatException('备份文件超过 64 MiB 限制');
  }
  return bytes;
}

String _decodeBackup(Uint8List bytes) => utf8.decode(bytes);
