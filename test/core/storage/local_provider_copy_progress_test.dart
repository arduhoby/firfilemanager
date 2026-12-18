import 'dart:async';
import 'dart:io';

import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mock_storage_provider.dart';

class _GatedDestination extends MockStorageProvider {
  final firstChunk = Completer<void>();
  final release = Completer<void>();
  var completed = false;

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    var bytesWritten = 0;
    await for (final chunk in data) {
      bytesWritten += chunk.length;
      if (!firstChunk.isCompleted) firstChunk.complete();
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.inProgress,
        bytesTransferred: bytesWritten,
      );
      if (!release.isCompleted) await release.future;
    }
    completed = true;
    yield TransferProgress(
      operation: TransferOperation.write,
      state: TransferState.completed,
      bytesTransferred: bytesWritten,
    );
  }
}

void main() {
  test('copy progress waits for a slow destination writer', () async {
    final directory = await Directory.systemTemp.createTemp(
      'fir-copy-progress-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final source = File('${directory.path}/source.bin');
    const totalBytes = 256 * 1024;
    await source.writeAsBytes(List<int>.filled(totalBytes, 7));

    final destination = _GatedDestination();
    final updates = <TransferProgress>[];
    final done = Completer<void>();
    LocalProvider()
        .copy(source.path, destination, '/target.bin')
        .listen(updates.add, onDone: done.complete);

    await destination.firstChunk.future;
    await Future<void>.delayed(const Duration(milliseconds: 20));

    expect(destination.completed, isFalse);
    expect(updates.last.bytesTransferred, lessThan(totalBytes));

    destination.release.complete();
    await done.future;

    expect(destination.completed, isTrue);
    expect(updates.last.state, TransferState.completed);
    expect(updates.last.bytesTransferred, totalBytes);
  });
}
