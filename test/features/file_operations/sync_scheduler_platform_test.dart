import 'package:fir_file_manager/features/file_operations/sync_job_models.dart';
import 'package:fir_file_manager/features/file_operations/sync_schedule_platform.dart';
import 'package:fir_file_manager/features/file_operations/sync_scheduler.dart';
import 'package:fir_file_manager/features/file_operations/sync_models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('scheduler reaches only the injected platform boundary', () async {
    final platform = _RecordingSchedulePlatform();
    final container = ProviderContainer(
      overrides: [syncSchedulePlatformProvider.overrideWithValue(platform)],
    );
    addTearDown(container.dispose);
    final job = SyncJob(
      id: 'job-1',
      name: 'Backup',
      source: const SyncEndpoint(
        providerId: 'local',
        path: '/source',
        displayName: 'Source',
      ),
      destination: const SyncEndpoint(
        providerId: 'local',
        path: '/destination',
        displayName: 'Destination',
      ),
      selectionPolicy: const SyncSelectionPolicy(),
      includedPaths: const {},
      excludedPaths: const {},
      schedule: const SyncSchedule(type: SyncScheduleType.daily),
      enabled: true,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    await container.read(syncSchedulerProvider.notifier).apply(job);
    await container.read(syncSchedulerProvider.notifier).remove(job.id);

    expect(platform.calls, ['remove', 'apply', 'remove']);
  });
}

class _RecordingSchedulePlatform implements SyncSchedulePlatform {
  final calls = <String>[];

  @override
  Future<void> apply({
    required Future<void> Function() linux,
    required Future<void> Function() windows,
    required Future<void> Function() android,
    required Future<void> Function() macos,
    required Future<void> Function() unsupported,
  }) async {
    calls.add('apply');
  }

  @override
  Future<void> remove({
    required Future<void> Function() linux,
    required Future<void> Function() windows,
    required Future<void> Function() android,
    required Future<void> Function() macos,
  }) async {
    calls.add('remove');
  }
}
