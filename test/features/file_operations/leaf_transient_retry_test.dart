// A folder copy to WebDAV over the internet stopped when the connection
// dropped once ("bağlantı kesildi"): the file was never tried again. A
// dropped connection is temporary, so the shared leaf transfer retries the
// file a few times; a permanent failure still stops at once.
import 'dart:io';

import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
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

/// Fails the first [failures] writes, as a server whose connection drops.
class _FlakyTarget extends MockStorageProvider {
  _FlakyTarget({required this.failures, required this.transient});

  int failures;
  final bool transient;
  var writes = 0;

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    writes++;
    if (failures > 0) {
      failures--;
      await data.drain<void>();
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: 'bağlantı kesildi',
        transient: transient,
      );
      return;
    }
    yield* super.write(path, data, cancelToken: cancelToken);
  }
}

void main() {
  late Directory temporary;
  late List<Duration> savedDelays;

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('fir-retry-');
    Directory('${temporary.path}/klasor').createSync();
    File('${temporary.path}/klasor/a.bin').writeAsBytesSync([1, 2, 3]);
    savedDelays = FileOperationsService.leafRetryDelays;
    FileOperationsService.leafRetryDelays = const [
      Duration(milliseconds: 1),
      Duration(milliseconds: 1),
      Duration(milliseconds: 1),
    ];
  });

  tearDown(() async {
    FileOperationsService.leafRetryDelays = savedDelays;
    await temporary.delete(recursive: true);
  });

  Future<TransferProgress> copyTo(_FlakyTarget target) {
    final container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(_NoVerification.new)],
    );
    addTearDown(container.dispose);
    return container
        .read(fileOperationsServiceProvider.notifier)
        .copy(
          sourceProvider: LocalProvider(),
          entries: [
            FileEntry(
              name: 'klasor',
              path: '${temporary.path}/klasor',
              isDirectory: true,
            ),
          ],
          destProvider: target,
          destPath: '/hedef',
        );
  }

  test('a dropped connection is retried and the copy completes', () async {
    final target = _FlakyTarget(failures: 2, transient: true);

    final result = await copyTo(target);

    expect(result.state, TransferState.completed, reason: result.error);
    expect(target.writes, 3);
    expect(await target.exists('/hedef/klasor/a.bin'), isTrue);
  });

  test(
    'a connection that keeps dropping gives up after three retries',
    () async {
      final target = _FlakyTarget(failures: 100, transient: true);

      final result = await copyTo(target);

      expect(result.state, TransferState.failed);
      expect(result.error, contains('bağlantı kesildi'));
      expect(target.writes, 4);
    },
  );

  test('a permanent failure is not retried', () async {
    final target = _FlakyTarget(failures: 1, transient: false);

    final result = await copyTo(target);

    expect(result.state, TransferState.failed);
    expect(target.writes, 1);
  });
}
