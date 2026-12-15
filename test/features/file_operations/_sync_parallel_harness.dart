import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:fir_file_manager/features/file_operations/sync_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class _StaticSettings extends Settings {
  _StaticSettings(this.verifyCopies);

  final bool verifyCopies;

  @override
  SettingsState build() =>
      SettingsState(loaded: true, verifyCopies: verifyCopies);
}

/// Runs `executeSync` against a container with content verification off, the
/// same wiring the batch tests use.
Future<SyncExecutionResult> runExecuteSync({
  required StorageProvider sourceProvider,
  required StorageProvider destProvider,
  required String destPath,
  required List<SyncItem> items,
  CancelToken? cancelToken,
}) async {
  final container = ProviderContainer(
    overrides: [settingsProvider.overrideWith(() => _StaticSettings(false))],
  );
  try {
    return await container
        .read(fileOperationsServiceProvider.notifier)
        .executeSync(
          sourceProvider: sourceProvider,
          destProvider: destProvider,
          destPath: destPath,
          selectedItems: items,
          operationCancelToken: cancelToken,
        );
  } finally {
    container.dispose();
  }
}
