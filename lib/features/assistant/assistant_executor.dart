import '../../core/storage/models/transfer_progress.dart';
import '../file_operations/file_operations_service.dart';
import '../file_operations/file_operations_state.dart';
import 'assistant_planner.dart';

/// Runs an approved proposal through the single operation engine, so it is
/// queued, locked, cancellable and verified like every other operation
/// (AGENTS.md §3A). Call it only after the user approved [proposal].
class AssistantExecutor {
  AssistantExecutor(this._service);

  final FileOperationsService _service;

  /// The transfer's result; null for operations that report none.
  ///
  /// No overwrite decision is passed, so an existing item at the
  /// destination is kept and the new one gets a "copy" name.
  Future<TransferProgress?> run(FileOperationProposal proposal) async {
    switch (proposal) {
      case TransferProposal(isMove: false):
        return _service.copy(
          sourceProvider: proposal.sourceProvider,
          entries: proposal.sources,
          destProvider: proposal.destProvider,
          destPath: proposal.destPath,
        );
      case TransferProposal(isMove: true):
        return _service.move(
          sourceProvider: proposal.sourceProvider,
          entries: proposal.sources,
          destProvider: proposal.destProvider,
          destPath: proposal.destPath,
        );
      case RenameProposal():
        await _service.rename(
          provider: proposal.provider,
          entry: proposal.entry,
          newName: proposal.newName,
        );
        return null;
      case CreateFolderProposal():
        await _service.mkdir(
          provider: proposal.provider,
          parentPath: proposal.parentPath,
          name: proposal.name,
        );
        return null;
      case CompressProposal():
        // One target: the engine's multi-panel compress with a single
        // destination folder, named by a panel id the assistant owns.
        const target = PanelId('assistant');
        final result = await _service.compressToPanels(
          entries: proposal.sources,
          sourceProvider: proposal.provider,
          destinationPanelIds: const [target],
          destinationPaths: {target: proposal.destPath},
          archiveName: proposal.archiveName,
          format: proposal.format,
          exclusion: proposal.exclusion,
        );
        final outcome = result.targets.single;
        return TransferProgress(
          operation: TransferOperation.zip,
          state: outcome.isSuccessful
              ? TransferState.completed
              : result.wasCancelled
              ? TransferState.cancelled
              : TransferState.failed,
          error: outcome.error,
        );
      case ExtractProposal():
        return _service.extractArchive(
          archivePath: proposal.archive.path,
          destDir: proposal.destPath,
        );
    }
  }
}
