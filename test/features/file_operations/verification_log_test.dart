// A copy with verification switched off logged "verified=true" although
// nothing was checked. The log must say the check was not requested.
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

class _NoVerification extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: false);
}

void main() {
  test(
    'a copy without verification does not log that it was verified',
    () async {
      final container = ProviderContainer(
        overrides: [settingsProvider.overrideWith(_NoVerification.new)],
      );
      addTearDown(container.dispose);
      final service = container.read(fileOperationsServiceProvider.notifier);
      final entry = FileEntry(
        name: 'a.bin',
        path: '/source/a.bin',
        isDirectory: false,
        size: 4,
      );
      final source = MockStorageProvider()
        ..addEntry(entry, content: [1, 2, 3, 4]);
      final lines = <String>[];
      final savedDebugPrint = debugPrint;
      debugPrint = (message, {wrapWidth}) => lines.add(message ?? '');
      addTearDown(() => debugPrint = savedDebugPrint);

      final result = await service.copy(
        sourceProvider: source,
        entries: [entry],
        destProvider: MockStorageProvider(),
        destPath: '/target',
      );

      expect(result.state, TransferState.completed);
      final finished = lines.singleWhere(
        (line) => line.startsWith('TRANSFER VERIFICATION FINISHED'),
      );
      expect(finished, contains('verified=not-requested'));
    },
  );
}
