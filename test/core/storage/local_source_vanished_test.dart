// A file that disappeared from the source while a large folder was copied
// (a temporary file another program deleted) reached the user as a raw
// `PathNotFoundException`. The local provider must report it as a
// StorageException with a plain message (AGENTS.md: raw errors never leave
// the adapter).
import 'dart:io';

import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mock_storage_provider.dart';

/// Deletes the source file just before it starts reading, as another program
/// would during a long copy.
class _VanishingSourceTarget extends MockStorageProvider {
  _VanishingSourceTarget(this.source);

  final File source;

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) {
    source.deleteSync();
    return super.write(path, data, cancelToken: cancelToken);
  }
}

void main() {
  test('a source file that vanishes mid-copy is a StorageException', () async {
    final temporary = await Directory.systemTemp.createTemp('fir-vanish-');
    addTearDown(() => temporary.delete(recursive: true));
    final source = File('${temporary.path}/gecici.tmp')
      ..writeAsStringSync('veri');

    Object? failure;
    try {
      await LocalProvider()
          .copy(source.path, _VanishingSourceTarget(source), '/hedef.tmp')
          .last;
    } catch (error) {
      failure = error;
    }

    expect(failure, isA<StorageException>());
    final storage = failure! as StorageException;
    expect(storage.code, StorageException.notFound);
    expect(storage.message, contains('kaynakta bulunamadı'));
  });
}
