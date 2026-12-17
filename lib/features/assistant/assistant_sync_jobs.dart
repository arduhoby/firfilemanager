import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/storage_provider.dart';
import '../file_operations/sync_job_models.dart';
import '../file_operations/sync_job_runner.dart';
import '../file_operations/sync_models.dart';
import '../file_operations/sync_repositories.dart';
import '../file_operations/sync_scheduler.dart';

/// Saved jobs as the assistant uses them: the same repository, scheduler
/// and runner as the SmartSync screens. Tests replace it.
abstract class AssistantSyncJobs {
  /// Saves the job and sets up its schedule; a schedule that cannot be set
  /// up leaves no job behind.
  Future<SyncJob> save({
    required String name,
    required StorageProvider sourceProvider,
    required String sourcePath,
    required StorageProvider destinationProvider,
    required String destinationPath,
    required SyncSchedule schedule,
  });

  Future<SyncRunReport> run(SyncJob job);
}

/// The id a saved job stores for a storage: "local" or the connection's id,
/// as SmartSync's runner resolves it.
@visibleForTesting
String syncProviderId(StorageProvider provider) =>
    provider.profile?.id ?? 'local';

class _SmartSyncJobs implements AssistantSyncJobs {
  _SmartSyncJobs(this._ref);

  final Ref _ref;

  @override
  Future<SyncJob> save({
    required String name,
    required StorageProvider sourceProvider,
    required String sourcePath,
    required StorageProvider destinationProvider,
    required String destinationPath,
    required SyncSchedule schedule,
  }) async {
    final repository = _ref.read(syncJobRepositoryProvider.notifier);
    final job = await repository.create(
      name: name,
      source: SyncEndpoint(
        providerId: syncProviderId(sourceProvider),
        path: sourcePath,
        displayName: sourceProvider.displayName,
      ),
      destination: SyncEndpoint(
        providerId: syncProviderId(destinationProvider),
        path: destinationPath,
        displayName: destinationProvider.displayName,
      ),
      selectionPolicy: const SyncSelectionPolicy(),
      includedPaths: const {},
      excludedPaths: const {},
      schedule: schedule,
    );
    try {
      await _ref.read(syncSchedulerProvider.notifier).apply(job);
    } on Object {
      await repository.delete(job.id);
      rethrow;
    }
    return job;
  }

  @override
  Future<SyncRunReport> run(SyncJob job) =>
      _ref.read(syncJobRunnerProvider.notifier).run(job);
}

final assistantSyncJobsProvider = Provider<AssistantSyncJobs>(
  _SmartSyncJobs.new,
);
