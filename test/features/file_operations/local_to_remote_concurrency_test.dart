// A folder of many small files uploaded to WebDAV much slower than to SMB:
// each file costs several HTTP round trips. Reading a local disk is not
// what limits such an upload, so the destination's own limit decides how
// many files go at once; a local-to-local copy keeps its own limit.
import 'dart:io';

import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/parallel_transfer_capable.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

class _NoVerification extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: false);
}

/// A remote target that takes eight uploads at once and records the peak.
class _RemoteTarget extends MockStorageProvider
    implements ParallelTransferCapable {
  @override
  int get maxConcurrentLeafTransfers => 8;

  int inFlight = 0;
  int peak = 0;

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    inFlight++;
    if (inFlight > peak) peak = inFlight;
    try {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      yield* super.write(path, data, cancelToken: cancelToken);
    } finally {
      inFlight--;
    }
  }
}

void main() {
  test(
    'a local folder uploads as many files at once as the target takes',
    () async {
      final temporary = await Directory.systemTemp.createTemp('fir-par-');
      addTearDown(() => temporary.delete(recursive: true));
      final folder = Directory('${temporary.path}/klasor')..createSync();
      for (var i = 0; i < 24; i++) {
        File('${folder.path}/f$i.txt').writeAsStringSync('$i');
      }
      final container = ProviderContainer(
        overrides: [settingsProvider.overrideWith(_NoVerification.new)],
      );
      addTearDown(container.dispose);
      final target = _RemoteTarget();

      final result = await container
          .read(fileOperationsServiceProvider.notifier)
          .copy(
            sourceProvider: LocalProvider(),
            entries: [
              FileEntry(name: 'klasor', path: folder.path, isDirectory: true),
            ],
            destProvider: target,
            destPath: '/hedef',
          );

      expect(result.state, TransferState.completed, reason: result.error);
      expect(target.peak, 8);
    },
  );
}
