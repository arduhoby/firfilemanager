import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/settings/settings_provider.dart';
import '../../core/storage/models/file_entry.dart';
import '../../core/storage/models/transfer_progress.dart';
import '../../core/storage/inventory/file_tree_inventory.dart';
import '../../core/storage/inventory/file_tree_inventory_service.dart';
import '../../core/storage/inventory/file_tree_verification_service.dart';
import '../../core/storage/connection_transfer_policy_runtime.dart';
import '../../core/storage/manual_multipart_provider.dart';
import '../../core/storage/continuous_progress_reporting.dart';
import '../../core/storage/parallel_transfer_capable.dart';
import '../../core/storage/remote_transfer_failure.dart';
import '../../core/storage/secure_erase_capable.dart';
import '../../core/storage/storage_provider.dart';
import '../../core/utils/worker_pool.dart';
import '../../core/storage/providers/local_provider.dart';
import '../../core/storage/permissions/permission_recovery.dart';
import '../../core/storage/storage_provider_service.dart';
import 'streaming_transfer_plan.dart';
import 'sync_models.dart';
import 'file_operations_state.dart';
import 'archive_service.dart';
import 'file_chunk_service.dart';
import 'multi_panel_transfer_coordinator.dart';
import 'operation_manager/operation_job.dart';
import 'operation_manager/operation_resource.dart';
import 'operation_manager/operation_scheduler.dart';
import '../shell_adaptive/panel_controller.dart';

part 'file_operations_service.g.dart';

class _EntryTransferPlan {
  const _EntryTransferPlan({
    required this.files,
    required this.totalBytes,
    this.directories = const [],
    this.manifestFiles = const [],
    this.streaming,
  });

  final List<FileEntry> files;
  final List<FileTreeInventoryItem> directories;
  final List<FileTreeInventoryItem> manifestFiles;
  final int totalBytes;

  /// The live source walk this plan was snapshotted from.
  ///
  /// `Move` deletes sources only after re-reading this plan's full manifest, so
  /// it must be taken after the walk finished, not from the snapshot made when
  /// the transfer started.
  final StreamingTransferPlan? streaming;

  int get totalFiles => files.length;
}

class _TransferPlan {
  const _TransferPlan(this.roots);

  _TransferPlan.fromStreaming(
    Map<String, StreamingTransferPlan> plans, {
    bool requireCompleteWalk = false,
  }) : roots = {
         for (final entry in plans.entries)
           if (!requireCompleteWalk || entry.value.isWalkComplete)
             entry.key: _EntryTransferPlan(
               files: entry.value.leaves,
               manifestFiles: entry.value.manifestFiles,
               directories: entry.value.directories,
               totalBytes: entry.value.discoveredBytes,
               streaming: entry.value,
             ),
       };

  final Map<String, _EntryTransferPlan> roots;

  int get totalBytes =>
      roots.values.fold(0, (sum, root) => sum + root.totalBytes);

  int get totalFiles =>
      roots.values.fold(0, (sum, root) => sum + root.totalFiles);
}

class _DeletePlan {
  const _DeletePlan({required this.files, required this.directories});

  final List<FileEntry> files;
  final List<FileEntry> directories;

  int get totalBytes => files.fold(0, (sum, entry) => sum + entry.size);

  int get totalItems => files.length + directories.length;
}

class _ResolvedRecoveryTargets {
  const _ResolvedRecoveryTargets({
    required this.sourcePaths,
    required this.targetPaths,
    required this.targetsBySource,
    required this.overwrittenTargetPaths,
    required this.skippedCount,
    required this.cancelled,
  });

  final List<String> sourcePaths;
  final List<String> targetPaths;
  final Map<String, String> targetsBySource;
  final Set<String> overwrittenTargetPaths;
  final int skippedCount;
  final bool cancelled;
}

/// Service that executes file operations (copy, move, delete, rename, mkdir)
/// and updates the [OperationProgress] state.
///
/// All operations are async and report progress via [OperationProgress] provider.
/// Operations can be cancelled via [CancelToken].
@Riverpod(keepAlive: true)
class FileOperationsService extends _$FileOperationsService {
  final Set<CancelToken> _activeTokens = {};
  final Set<PauseToken> _activePauseTokens = {};
  final OperationScheduler _operationScheduler = OperationScheduler();
  final Set<String> _scheduledOperationIds = {};
  static const _inventoryService = FileTreeInventoryService();
  static const _verificationService = FileTreeVerificationService();

  /// Temporarily pauses all active transfer operations.
  void pauseOperation() {
    for (final token in _activeTokens) {
      token.pauseToken?.pause();
    }
    for (final token in _activePauseTokens) {
      token.pause();
    }
  }

  /// Resumes all paused transfer operations.
  void resumeOperation() {
    for (final token in _activeTokens) {
      token.pauseToken?.resume();
    }
    for (final token in _activePauseTokens) {
      token.resume();
    }
  }

  /// Toggles pause/resume state for all active transfer operations.
  void togglePauseOperation() {
    for (final token in _activeTokens) {
      token.pauseToken?.toggle();
    }
    for (final token in _activePauseTokens) {
      token.toggle();
    }
  }

  /// Read-only scheduler data for the future operation-center UI.
  Stream<List<OperationJobSnapshot>> get operationSnapshots =>
      _operationScheduler.states;
  List<OperationJobSnapshot> get operationSnapshot =>
      _operationScheduler.snapshot;

  /// Cancels one scheduled operation without affecting the others.
  ///
  /// A second request is rejected once a running operation is already
  /// transitioning to cancellation.
  bool cancelScheduledOperation(String operationId) {
    for (final snapshot in _operationScheduler.snapshot) {
      if (snapshot.id == operationId &&
          (snapshot.state == OperationJobState.queued ||
              snapshot.state == OperationJobState.waitingForResources ||
              snapshot.state == OperationJobState.running)) {
        return _operationScheduler.cancel(operationId);
      }
    }
    return false;
  }

  Future<bool> _copyVerificationEnabled() async {
    final current = ref.read(settingsProvider);
    if (current.loaded) return current.verifyCopies;
    final settings = ref.read(settingsProvider.notifier);
    await settings.loaded;
    return ref.read(settingsProvider).verifyCopies;
  }

  @override
  void build() {
    // No state needed — this is a service provider
    ref.onDispose(() => _operationScheduler.close());
  }

  PermissionRecoveryRequest? _recoveryForTransfer({
    required Object error,
    required StorageProvider sourceProvider,
    required StorageProvider destProvider,
    required List<String> sourcePaths,
    required String destinationPath,
    required bool isMove,
    List<String> targetPaths = const [],
  }) {
    if (sourceProvider is! LocalProvider || destProvider is! LocalProvider) {
      return null;
    }
    final operation = isMove
        ? PermissionRecoveryOperation.move
        : PermissionRecoveryOperation.copy;
    return PermissionRecoveryPolicy.recoveryRequest(
          provider: sourceProvider,
          error: error,
          operation: operation,
          sourcePaths: sourcePaths,
          destinationPath: destinationPath,
          targetPaths: targetPaths,
        ) ??
        PermissionRecoveryPolicy.recoveryRequest(
          provider: destProvider,
          error: error,
          operation: operation,
          sourcePaths: sourcePaths,
          destinationPath: destinationPath,
          targetPaths: targetPaths,
        );
  }

  StorageProvider _unwrapProvider(StorageProvider provider) =>
      provider is ManualMultipartProvider ? provider.delegate : provider;

  bool _sameProvider(StorageProvider left, StorageProvider right) {
    final unwrappedLeft = _unwrapProvider(left);
    final unwrappedRight = _unwrapProvider(right);
    return identical(unwrappedLeft, unwrappedRight) ||
        (unwrappedLeft is LocalProvider && unwrappedRight is LocalProvider) ||
        (unwrappedLeft.profile != null &&
            unwrappedLeft.profile?.id == unwrappedRight.profile?.id);
  }

  String _operationProviderId(StorageProvider provider) =>
      _unwrapProvider(provider).profile?.id ?? 'local';

  Future<StorageProvider> _destinationProviderForTransfer(
    StorageProvider provider,
  ) async {
    final profile = provider.profile;
    if (profile == null) return provider;
    final runtime = ConnectionTransferPolicyRuntime.instance;
    await runtime.ensureLoaded(profile.id);
    final policy = runtime.forConnection(profile.id);
    if (!policy.splittingEnabled) return provider;
    return ManualMultipartProvider(
      delegate: provider,
      partSizeBytes: policy.partSizeMb * 1024 * 1024,
    );
  }

  Future<void> _recordRemoteSizeLimitFailure(
    StorageProvider provider,
    Object error,
  ) async {
    final profile = _unwrapProvider(provider).profile;
    if (profile == null) return;
    final failure = RemoteTransferFailureClassifier.classify(error);
    if (failure == null) return;
    await ConnectionTransferPolicyRuntime.instance.recordSizeLimitError(
      profile.id,
      error,
    );
  }

  void _publishQueuedProgress(TransferOperation operation, int totalFiles) {
    ref
        .read(operationProgressProvider.notifier)
        .setProgress(
          TransferProgress(
            operation: operation,
            state: TransferState.inProgress,
            currentFile: FileEntry(
              name: 'İşlem sırada...',
              path: '',
              isDirectory: true,
              size: 0,
            ),
            totalFiles: totalFiles,
          ),
        );
  }

  String _comparisonPath(StorageProvider provider, String path) {
    var normalized = provider.normalizePath(path).replaceAll('\\', '/');
    while (normalized.length > 1 && normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    return Platform.isWindows && provider is LocalProvider
        ? normalized.toLowerCase()
        : normalized;
  }

  bool _isSameOrDescendantPath({
    required StorageProvider provider,
    required String ancestor,
    required String candidate,
  }) {
    final normalizedAncestor = _comparisonPath(provider, ancestor);
    final normalizedCandidate = _comparisonPath(provider, candidate);
    return normalizedCandidate == normalizedAncestor ||
        normalizedCandidate.startsWith('$normalizedAncestor/');
  }

  /// The closing note naming what a copy left out on purpose (links the
  /// destination cannot hold, sockets, pipes), or null when nothing was.
  static String? _skippedNotice(
    List<FileEntry> entries,
    Map<String, StreamingTransferPlan> plans,
  ) {
    final names = [
      for (final entry in entries)
        for (final skip
            in plans[entry.path]?.skipped ?? const <FileTreeInventorySkip>[])
          entry.isDirectory
              ? '${entry.name}/${skip.relativePath} (${skip.reason})'
              : '${skip.relativePath} (${skip.reason})',
    ];
    if (names.isEmpty) return null;
    const shown = 5;
    final more = names.length > shown
        ? ' ve ${names.length - shown} öğe daha'
        : '';
    return '${names.length} öğe atlandı: '
        '${names.take(shown).join(', ')}$more.';
  }

  /// Whether two paths name the same directory under [provider].
  bool _isSameDirectoryPath({
    required StorageProvider provider,
    required String a,
    required String b,
  }) => _comparisonPath(provider, a) == _comparisonPath(provider, b);

  Future<String> _canonicalLocalPath(String path) async {
    var existing = p.normalize(path);
    final missingSegments = <String>[];
    while (FileSystemEntity.typeSync(existing, followLinks: false) ==
        FileSystemEntityType.notFound) {
      final parent = p.dirname(existing);
      if (parent == existing) {
        throw StateError('Target path has no existing ancestor: $path');
      }
      missingSegments.insert(0, p.basename(existing));
      existing = parent;
    }
    try {
      // resolveSymbolicLinks resolves links in every ancestor, not merely a
      // final link. This prevents a target such as `alias/child` from hiding
      // a descent into the source tree behind an existing directory alias.
      existing = switch (FileSystemEntity.typeSync(
        existing,
        followLinks: false,
      )) {
        FileSystemEntityType.directory => await Directory(
          existing,
        ).resolveSymbolicLinks(),
        FileSystemEntityType.file => await File(
          existing,
        ).resolveSymbolicLinks(),
        FileSystemEntityType.link => await Link(
          existing,
        ).resolveSymbolicLinks(),
        _ => throw StateError('Unsupported target ancestor: $existing'),
      };
    } on FileSystemException catch (error) {
      throw StateError(
        'Target path contains an unresolved symbolic link: $error',
      );
    }
    return p.normalize(p.joinAll([existing, ...missingSegments]));
  }

  Future<void> _guardTransferTarget({
    required StorageProvider sourceProvider,
    required StorageProvider destProvider,
    required FileEntry source,
    required String targetPath,
  }) async {
    if (!_sameProvider(sourceProvider, destProvider)) return;
    if (sourceProvider is LocalProvider && destProvider is LocalProvider) {
      final canonicalSource = await _canonicalLocalPath(source.path);
      final canonicalTarget = await _canonicalLocalPath(targetPath);
      if (_comparisonPath(sourceProvider, canonicalSource) ==
              _comparisonPath(destProvider, canonicalTarget) ||
          (source.isDirectory &&
              _isSameOrDescendantPath(
                provider: sourceProvider,
                ancestor: canonicalSource,
                candidate: canonicalTarget,
              ))) {
        throw StateError(
          'Kaynak kendi üzerine veya kendi altına kopyalanamaz/taşınamaz: '
          '${source.path} -> $targetPath',
        );
      }
      return;
    }
    final samePath =
        _comparisonPath(sourceProvider, source.path) ==
        _comparisonPath(destProvider, targetPath);
    if (samePath ||
        (source.isDirectory &&
            _isSameOrDescendantPath(
              provider: sourceProvider,
              ancestor: source.path,
              candidate: targetPath,
            ))) {
      throw StateError(
        'Kaynak kendi üzerine veya kendi altına kopyalanamaz/taşınamaz: '
        '${source.path} -> $targetPath',
      );
    }
  }

  Future<String> _createBackupPath(
    StorageProvider provider,
    String targetPath,
  ) async {
    final parent = provider.dirname(targetPath);
    final name = provider.basename(targetPath);
    var counter = 0;
    while (true) {
      final suffix = counter == 0 ? '' : '-$counter';
      final candidate = provider.joinPath(
        parent,
        '.$name.fir-backup-${DateTime.now().microsecondsSinceEpoch}$suffix',
      );
      if (!await provider.exists(candidate)) return candidate;
      counter++;
    }
  }

  Future<String> _backupExistingTarget(
    StorageProvider provider,
    String targetPath,
  ) async {
    if (!provider.supports(ProviderCapability.move)) {
      throw StateError(
        'Bu bağlantı mevcut hedefi güvenli biçimde yedekleyemiyor. '
        'Üzerine yazmak yerine yeniden adlandırın: $targetPath',
      );
    }
    final backupPath = await _createBackupPath(provider, targetPath);
    await provider.move(targetPath, backupPath);
    return backupPath;
  }

  Future<void> _restoreBackup({
    required StorageProvider provider,
    required String targetPath,
    required String backupPath,
  }) async {
    if (!await provider.exists(backupPath)) {
      throw StateError('Geri yüklenecek hedef yedeği bulunamadı: $backupPath');
    }
    if (await provider.exists(targetPath)) await provider.delete(targetPath);
    await provider.move(backupPath, targetPath);
  }

  /// Opens the shared target transaction used by every operation that writes
  /// a target (AGENTS.md §3A): an existing target is moved to a backup first,
  /// so a failed or cancelled write can be rolled back and a verified write
  /// can be committed.
  Future<_TargetTransaction> _beginTargetTransaction({
    required StorageProvider provider,
    required String targetPath,
    required bool targetExists,
  }) async {
    return _TargetTransaction(
      provider: provider,
      targetPath: targetPath,
      backupPath: targetExists
          ? await _backupExistingTarget(provider, targetPath)
          : null,
    );
  }

  /// Commits a verified target by removing its backup. A backup that cannot
  /// be removed does not undo the verified target: it is returned as a
  /// warning for the operation's result.
  Future<String?> _commitTargetTransaction(
    _TargetTransaction transaction,
  ) async {
    final backupPath = transaction.backupPath;
    if (backupPath == null) return null;
    final provider = transaction.provider;
    try {
      if (await provider.exists(backupPath)) await provider.delete(backupPath);
      return null;
    } catch (error) {
      return 'Yeni hedef doğrulandı; eski hedef yedeği silinemedi: $error';
    }
  }

  /// Rolls a target back: the backup is restored, or a target this
  /// operation created is removed. Throws when the rollback itself fails.
  Future<void> _rollbackTargetTransaction(
    _TargetTransaction transaction,
  ) async {
    final provider = transaction.provider;
    final backupPath = transaction.backupPath;
    if (backupPath != null) {
      await _restoreBackup(
        provider: provider,
        targetPath: transaction.targetPath,
        backupPath: backupPath,
      );
    } else if (await provider.exists(transaction.targetPath)) {
      await provider.delete(transaction.targetPath);
    }
  }

  Future<_ResolvedRecoveryTargets> _resolveRecoveryTargets({
    required List<FileEntry> entries,
    required StorageProvider sourceProvider,
    required StorageProvider destProvider,
    required String destPath,
    Future<String?> Function(String fileName)? overwriteCallback,
  }) async {
    final sourcePaths = <String>[];
    final targetPaths = <String>[];
    final targetsBySource = <String, String>{};
    final overwrittenTargetPaths = <String>{};
    var skippedCount = 0;
    final dirName = destProvider.normalizePath(destPath);
    for (final entry in entries) {
      var targetPath = destProvider.joinPath(dirName, entry.name);
      if (await destProvider.exists(targetPath)) {
        final decision = overwriteCallback != null
            ? await overwriteCallback(entry.name)
            : 'rename';
        if (decision == null) {
          return const _ResolvedRecoveryTargets(
            sourcePaths: [],
            targetPaths: [],
            targetsBySource: {},
            overwrittenTargetPaths: {},
            skippedCount: 0,
            cancelled: true,
          );
        }
        if (decision == 'skip') {
          skippedCount++;
          continue;
        }
        if (decision == 'rename') {
          var counter = 1;
          final originalName = destProvider.basename(targetPath);
          while (await destProvider.exists(targetPath)) {
            if (!entry.isDirectory && originalName.contains('.')) {
              final dotIndex = originalName.lastIndexOf('.');
              final base = originalName.substring(0, dotIndex);
              final ext = originalName.substring(dotIndex);
              targetPath = destProvider.joinPath(
                dirName,
                '$base copy $counter$ext',
              );
            } else {
              targetPath = destProvider.joinPath(
                dirName,
                '$originalName copy $counter',
              );
            }
            counter++;
          }
        } else {
          overwrittenTargetPaths.add(targetPath);
        }
      }
      await _guardTransferTarget(
        sourceProvider: sourceProvider,
        destProvider: destProvider,
        source: entry,
        targetPath: targetPath,
      );
      sourcePaths.add(entry.path);
      targetPaths.add(targetPath);
      targetsBySource[entry.path] = targetPath;
    }
    return _ResolvedRecoveryTargets(
      sourcePaths: sourcePaths,
      targetPaths: targetPaths,
      targetsBySource: targetsBySource,
      overwrittenTargetPaths: overwrittenTargetPaths,
      skippedCount: skippedCount,
      cancelled: false,
    );
  }

  /// Measures one selected root after its transfer finished.
  ///
  /// Move deletes the source only after re-reading this exact manifest, so the
  /// measurement must complete before the first source path is removed.
  Future<_EntryTransferPlan> _measureEntryPlan(
    StorageProvider provider,
    FileEntry entry, {
    CancelToken? cancelToken,
  }) async {
    final inventory = await _inventoryService.scan(
      provider,
      entry.path,
      options: const FileTreeInventoryOptions(followSymbolicLinks: false),
      cancelToken: cancelToken,
    );
    if (!inventory.isComplete) {
      throw StateError(
        'Cannot plan transfer: inventory has ${inventory.issues.length} '
        'issue(s). ${inventory.issues.take(3).map((issue) {
          final path = issue.relativePath.isEmpty ? entry.path : provider.joinPath(entry.path, issue.relativePath);
          return '$path: ${issue.message}';
        }).join('; ')}',
      );
    }
    final files = inventory.items
        .where((item) => item.type != FileTreeEntryType.directory)
        .map(_inventoryItemToEntry)
        .toList(growable: false);
    return _EntryTransferPlan(
      files: files,
      manifestFiles: inventory.items
          .where((item) => item.type != FileTreeEntryType.directory)
          .toList(growable: false),
      directories: inventory.items
          .where((item) => item.type == FileTreeEntryType.directory)
          .toList(growable: false),
      totalBytes: files.fold(0, (total, file) => total + file.size),
    );
  }

  /// Copies a directory root straight from the streaming plan.
  ///
  /// Discovery and transfer share one pass: each leaf is queued the instant the
  /// walk finds it, so the first byte moves before the tree is measured. The
  /// directory skeleton is created up front (`mkdir` is idempotent) while the
  /// walk continues, and the walk's directory additions are mirrored as they
  /// arrive so deeply nested files never race their parent directory.
  Stream<TransferProgress> _copyDirectoryFromStreamingPlan({
    required StorageProvider sourceProvider,
    required StorageProvider destProvider,
    required String destRoot,
    required StreamingTransferPlan plan,
    required CancelToken cancelToken,
  }) {
    // The destination root is created before the returned stream is listened
    // to, so the first leaf never races its own parent directory.
    return Stream<TransferProgress>.fromFuture(
      _prepareDestRoot(destProvider, destRoot).then(
        (_) => TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.inProgress,
        ),
      ),
    ).asyncExpand(
      (_) => _streamLeavesFromPlan(
        sourceProvider: sourceProvider,
        destProvider: destProvider,
        destRoot: destRoot,
        plan: plan,
        cancelToken: cancelToken,
      ),
    );
  }

  Future<void> _prepareDestRoot(
    StorageProvider destProvider,
    String destRoot,
  ) async {
    if (!await destProvider.exists(destRoot)) {
      await destProvider.mkdir(destRoot);
    }
  }

  Stream<TransferProgress> _streamLeavesFromPlan({
    required StorageProvider sourceProvider,
    required StorageProvider destProvider,
    required String destRoot,
    required StreamingTransferPlan plan,
    required CancelToken cancelToken,
  }) async* {
    final pending = Queue<StreamedTransferFile>();
    final controller = StreamController<TransferProgress>();
    TransferProgress? terminalUpdate;
    Object? walkError;
    var feedDone = false;
    // Directory creation is serialized and runs alongside the copies. A leaf
    // waits only for its own folder (a remote target refuses a file whose
    // folder is missing); the queue is in walk order, so the folders above it
    // exist by then too. Waiting for every queued folder instead held back
    // the first file until the whole tree existed, minutes on a slow disk.
    // A directory that cannot be created stops the copy with its own reason:
    // leaves under it would only fail with a misleading "not found".
    var directoryWork = Future<void>.value();
    final directoryReady = <String, Future<void>>{};
    Object? directoryError;
    void ensureDirectory(String relativePath) {
      if (relativePath.isEmpty) return;
      directoryWork = directoryReady[relativePath] = directoryWork.then((
        _,
      ) async {
        if (cancelToken.isCancelled || directoryError != null) return;
        final target = destProvider.joinPath(destRoot, relativePath);
        try {
          if (!await destProvider.exists(target)) {
            await destProvider.mkdir(target);
          }
        } catch (error) {
          directoryError = error;
        }
      });
    }

    void drainNewDirectories(int from) {
      final directories = plan.directories;
      for (var index = from; index < directories.length; index++) {
        ensureDirectory(directories[index].relativePath);
      }
    }

    var walkedDirectories = 0;
    drainNewDirectories(walkedDirectories);
    walkedDirectories = plan.directories.length;

    // Idle workers sleep until the walk feeds a leaf or ends, instead of
    // polling the queue every millisecond.
    var fed = Completer<void>();
    void wakeWorkers() {
      if (!fed.isCompleted) fed.complete();
      fed = Completer<void>();
    }

    final subscription = plan.files.listen(
      (file) {
        pending.add(file);
        drainNewDirectories(walkedDirectories);
        walkedDirectories = plan.directories.length;
        wakeWorkers();
      },
      onDone: () {
        feedDone = true;
        wakeWorkers();
      },
      onError: (Object error) {
        walkError ??= error;
        feedDone = true;
        wakeWorkers();
      },
      cancelOnError: true,
    );

    final leafConcurrency = _leafTransferConcurrency(
      sourceProvider,
      destProvider,
    );

    // The queue is drained in the background so `yield*` can forward every
    // leaf update the moment it is produced.
    unawaited(() async {
      try {
        // Each worker pulls from the live queue, so copies begin as soon as the
        // walk feeds the first leaf; the walk itself never blocks the transfer.
        Future<void> worker() async {
          while (true) {
            if (cancelToken.isCancelled) return;
            if (pending.isEmpty) {
              if (feedDone || walkError != null) return;
              // Bounded, so a cancel is still seen if the walk goes quiet.
              await fed.future.timeout(
                const Duration(milliseconds: 100),
                onTimeout: () {},
              );
              continue;
            }
            final file = pending.removeFirst();
            final slash = file.relativePath.lastIndexOf('/');
            final folder = slash < 0
                ? ''
                : file.relativePath.substring(0, slash);
            await (folder.isEmpty
                ? Future<void>.value()
                : directoryReady[folder] ?? directoryWork);
            if (directoryError != null) return;
            final terminal = await _copyStreamedLeaf(
              sourceProvider: sourceProvider,
              destProvider: destProvider,
              destRoot: destRoot,
              file: file,
              cancelToken: cancelToken,
              emit: (update) => controller.add(update),
            );
            if (terminal != null) {
              terminalUpdate ??= terminal;
              return;
            }
          }
        }

        final workerCount = leafConcurrency < 1 ? 1 : leafConcurrency;
        await Future.wait([
          for (var index = 0; index < workerCount; index++) worker(),
        ]);
        await directoryWork;
        final failedDirectory = directoryError;
        if (terminalUpdate == null && failedDirectory != null) {
          terminalUpdate = TransferProgress(
            operation: TransferOperation.copy,
            state: TransferState.failed,
            error: failedDirectory is StorageException
                ? 'Klasör oluşturulamadı: ${failedDirectory.message}'
                      '${failedDirectory.path == null ? '' : ' (${failedDirectory.path})'}'
                : 'Klasör oluşturulamadı: $failedDirectory',
          );
        }
        if (terminalUpdate == null && walkError != null) {
          terminalUpdate = TransferProgress(
            operation: TransferOperation.copy,
            state: TransferState.failed,
            error: walkError.toString(),
          );
        }
      } catch (error) {
        terminalUpdate ??= TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.failed,
          error: error.toString(),
        );
      } finally {
        await subscription.cancel();
        await plan.dispose();
        final terminal = terminalUpdate;
        if (terminal != null) controller.add(terminal);
        await controller.close();
      }
    }());

    yield* controller.stream;
  }

  /// Copies one streamed leaf and reports every update through [emit].
  ///
  /// Returns the terminal failed/cancelled update, or null when the leaf
  /// finished normally. Integrity rule (AGENTS.md §3): the terminal update is
  /// only surfaced once this leaf has stopped writing to the destination.
  Future<TransferProgress?> _copyStreamedLeaf({
    required StorageProvider sourceProvider,
    required StorageProvider destProvider,
    required String destRoot,
    required StreamedTransferFile file,
    required CancelToken cancelToken,
    required void Function(TransferProgress update) emit,
  }) async {
    final target = destProvider.joinPath(destRoot, file.relativePath);
    await for (final update in _transferLeaf(
      sourceProvider: sourceProvider,
      destProvider: destProvider,
      source: file.entry,
      targetPath: target,
      cancelToken: cancelToken,
    )) {
      if (update.state == TransferState.failed ||
          update.state == TransferState.cancelled) {
        return update;
      }
      emit(update);
    }
    return null;
  }

  /// The single leaf transfer of the engine (AGENTS.md §3A): copy, move and
  /// sync move one file through this stream, so a fix here reaches all of
  /// them.
  ///
  /// It waits while the operation is paused before the file starts, forwards
  /// every provider update (terminal failed/cancelled updates included) with
  /// the file attributed, and, when [preserveModified] is set and the
  /// transfer completed, gives a local target the source's modification time.
  Stream<TransferProgress> _transferLeaf({
    required StorageProvider sourceProvider,
    required StorageProvider destProvider,
    required FileEntry source,
    required String targetPath,
    required CancelToken cancelToken,
    CopyOptions options = const CopyOptions(),
    bool preserveModified = false,
  }) async* {
    if (cancelToken.isPaused) await cancelToken.waitWhilePaused();
    if (cancelToken.isCancelled) {
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.cancelled,
        currentFile: source,
        totalBytes: source.size,
      );
      return;
    }
    var stopped = false;
    Stream<TransferProgress> startCopy(CancelToken token) =>
        sourceProvider.copy(
          source.path,
          destProvider,
          targetPath,
          options: options,
          cancelToken: token,
        );
    // A transient failure (dropped connection, timeout) is tried again after
    // each delay in [leafRetryDelays]; any other failure stops at once.
    for (var attempt = 0; ; attempt++) {
      final providerStream =
          sourceProvider is ContinuousProgressReporting &&
              destProvider is ContinuousProgressReporting
          ? _stallGuarded(
              source: source,
              cancelToken: cancelToken,
              start: startCopy,
            )
          : startCopy(cancelToken);
      TransferProgress? retrying;
      await for (final update in providerStream) {
        if (update.state == TransferState.failed &&
            update.transient &&
            attempt < leafRetryDelays.length &&
            !cancelToken.isCancelled) {
          retrying = update;
          continue;
        }
        yield update.currentFile == null
            ? update.copyWith(currentFile: source)
            : update;
        if (update.state == TransferState.failed ||
            update.state == TransferState.cancelled) {
          stopped = true;
        }
      }
      if (retrying == null) break;
      debugPrint(
        'TRANSFER RETRY: file=${source.path}, attempt=${attempt + 1}, '
        'error=${retrying.error}',
      );
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.inProgress,
        currentFile: source,
        totalBytes: source.size,
        stage:
            'Bağlantı koptu, yeniden deneniyor '
            '(${attempt + 1}/${leafRetryDelays.length})',
      );
      await Future<void>.delayed(leafRetryDelays[attempt]);
      if (cancelToken.isCancelled) {
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.cancelled,
          currentFile: source,
          totalBytes: source.size,
        );
        return;
      }
    }
    final modified = source.modified;
    if (!stopped &&
        preserveModified &&
        modified != null &&
        sourceProvider is LocalProvider &&
        destProvider is LocalProvider) {
      // Kept to the existing local-only scope; remote targets keep the
      // server's time, as before this step was shared.
      await File(targetPath).setLastModified(modified);
    }
  }

  /// Waits before each retry of a file that failed transiently (a dropped
  /// connection or a timeout). Three retries over about 17 seconds ride out
  /// a short network drop without hiding a server that is really gone.
  @visibleForTesting
  static List<Duration> leafRetryDelays = const [
    Duration(seconds: 2),
    Duration(seconds: 5),
    Duration(seconds: 10),
  ];

  /// Stage shown while the engine checks the copied target.
  static const String verificationStageLabel = 'Hedef doğrulanıyor';

  /// How long a transfer between two [ContinuousProgressReporting]
  /// endpoints may stay silent (outside a pause) before it counts as stalled.
  @visibleForTesting
  static Duration leafStallTimeout = const Duration(minutes: 2);

  /// How long a stalled transfer gets to stop after it was asked to abort,
  /// before the engine stops waiting for it.
  @visibleForTesting
  static Duration leafStallGrace = const Duration(seconds: 15);

  @visibleForTesting
  static Duration leafStallCheckInterval = const Duration(seconds: 1);

  /// Watches one leaf transfer for silence (AGENTS.md §3A: the single stall
  /// rule for copy, move and sync). The provider gets a per-leaf token
  /// linked to [cancelToken], so a stall aborts this file only. A stalled
  /// leaf ends as `failed` with a timeout message; if the provider does not
  /// stop within [leafStallGrace] (a read blocked in a socket), the engine
  /// stops listening to it. A user cancel stays `cancelled`.
  Stream<TransferProgress> _stallGuarded({
    required FileEntry source,
    required CancelToken cancelToken,
    required Stream<TransferProgress> Function(CancelToken leafToken) start,
  }) {
    final leafToken = CancelToken(
      operationId: cancelToken.operationId,
      pauseToken: cancelToken.pauseToken,
    );
    void forwardCancel() => leafToken.cancel();
    final controller = StreamController<TransferProgress>();
    StreamSubscription<TransferProgress>? subscription;
    Timer? watcher;
    var lastActivity = DateTime.now();
    DateTime? stalledAt;
    var closed = false;

    TransferProgress timedOut() => TransferProgress(
      operation: TransferOperation.copy,
      state: TransferState.failed,
      currentFile: source,
      totalBytes: source.size,
      error:
          'Aktarım ilerlemiyor: ${leafStallTimeout.inSeconds} sn boyunca '
          'veri akmadı (zaman aşımı).',
    );

    void finish([TransferProgress? last]) {
      if (closed) return;
      closed = true;
      watcher?.cancel();
      cancelToken.removeOnCancel(forwardCancel);
      if (last != null) controller.add(last);
      unawaited(controller.close());
    }

    controller.onListen = () {
      cancelToken.onCancel(forwardCancel);
      subscription = start(leafToken).listen(
        (update) {
          if (closed) return;
          lastActivity = DateTime.now();
          if (stalledAt != null && !cancelToken.isCancelled) {
            // The provider answered the stall abort; report it as the
            // timeout it is, not as a user cancel.
            if (update.isFinished) finish(timedOut());
            return;
          }
          controller.add(update);
        },
        onError: (Object error, StackTrace stack) {
          if (closed) return;
          if (stalledAt != null && !cancelToken.isCancelled) {
            finish(timedOut());
            return;
          }
          controller.addError(error, stack);
        },
        onDone: () {
          if (stalledAt != null && !cancelToken.isCancelled) {
            finish(timedOut());
          } else {
            finish();
          }
        },
      );
      watcher = Timer.periodic(leafStallCheckInterval, (_) {
        if (closed) return;
        final now = DateTime.now();
        if (cancelToken.isPaused) {
          // Time spent paused is not silence.
          lastActivity = now;
          return;
        }
        final abortedAt = stalledAt;
        if (abortedAt == null) {
          if (now.difference(lastActivity) >= leafStallTimeout) {
            stalledAt = now;
            leafToken.cancel();
          }
          return;
        }
        if (now.difference(abortedAt) >= leafStallGrace) {
          // The provider ignores the abort (blocked socket read). Stop
          // waiting for it; do not await the cancel, it may never complete.
          unawaited(subscription?.cancel());
          finish(
            cancelToken.isCancelled
                ? TransferProgress(
                    operation: TransferOperation.copy,
                    state: TransferState.cancelled,
                    currentFile: source,
                  )
                : timedOut(),
          );
        }
      });
    };
    controller.onCancel = () {
      final wasClosed = closed;
      finish();
      if (!wasClosed) unawaited(subscription?.cancel());
    };
    return controller.stream;
  }

  /// Leaf copies fan out only when BOTH providers are stateless per file and
  /// stream to disk/network without buffering whole files in memory
  /// ([ParallelTransferCapable]). Stateful protocols and the multipart
  /// staging wrapper keep the proven serial path (AGENTS.md §2.4, §7).
  /// Bound for the read-only destination probes of a sync comparison.
  ///
  /// Unlike a transfer, a comparison never writes a leaf, so the per-file
  /// state of FTP/SMB is not involved; the limit exists only to keep a remote
  /// server or a mobile connection from being flooded.
  static const int _probeOnlyConcurrency = 4;

  static int _leafTransferConcurrency(
    StorageProvider source,
    StorageProvider destination,
  ) {
    int limitOf(StorageProvider provider) {
      if (provider is ParallelTransferCapable) {
        return (provider as ParallelTransferCapable).maxConcurrentLeafTransfers;
      }
      return 1;
    }

    final destinationLimit = limitOf(destination);
    // Reading a local disk does not limit an upload to a server: each file
    // there costs network round trips, so the server's own limit decides.
    // A local-to-local copy keeps the disk's limit.
    if (source is LocalProvider && destination is! LocalProvider) {
      return destinationLimit < 1 ? 1 : destinationLimit;
    }
    final sourceLimit = limitOf(source);
    final limit = sourceLimit < destinationLimit
        ? sourceLimit
        : destinationLimit;
    return limit < 1 ? 1 : limit;
  }

  List<FileVerificationExpectation> _verificationExpectationsForEntry({
    required StorageProvider sourceProvider,
    required StorageProvider destProvider,
    required FileEntry entry,
    required String destEntryPath,
    required StreamingTransferPlan? plan,
  }) {
    if (!entry.isDirectory) {
      return [
        FileVerificationExpectation(
          sourceProvider: sourceProvider,
          sourcePath: entry.path,
          targetProvider: destProvider,
          targetPath: destEntryPath,
          expectedSize: entry.size,
          expectedSymlink: entry.symlink,
          expectedSymlinkTarget: entry.symlinkTarget,
        ),
      ];
    }
    if (plan == null) return const [];
    return plan.manifestFiles
        .map(
          (item) => FileVerificationExpectation(
            sourceProvider: sourceProvider,
            sourcePath: item.sourcePath,
            targetProvider: destProvider,
            targetPath: destProvider.joinPath(destEntryPath, item.relativePath),
            expectedSize: item.size,
            expectedSymlink: item.type == FileTreeEntryType.symbolicLink,
            expectedSymlinkTarget: item.symbolicLinkTarget,
          ),
        )
        .toList(growable: false);
  }

  FileEntry _inventoryItemToEntry(FileTreeInventoryItem item) => FileEntry(
    name: item.provider.basename(item.sourcePath),
    path: item.sourcePath,
    isDirectory: item.type == FileTreeEntryType.directory,
    size: item.size,
    modified: item.modified,
    hidden: item.hidden,
    symlink: item.type == FileTreeEntryType.symbolicLink,
    symlinkTarget: item.symbolicLinkTarget,
  );

  Future<_DeletePlan> _buildDeletePlan(
    StorageProvider provider,
    List<FileEntry> entries,
  ) async {
    final files = <FileEntry>[];
    final directories = <FileEntry>[];

    Future<void> visit(FileEntry entry) async {
      if (!entry.isDirectory) {
        files.add(entry);
        return;
      }
      if (!entry.symlink) {
        final children = await provider.list(
          entry.path,
          const ListOptions(showHidden: true),
        );
        for (final child in children) {
          await visit(child);
        }
      }
      directories.add(entry);
    }

    for (final entry in entries) {
      await visit(entry);
    }
    return _DeletePlan(files: files, directories: directories);
  }

  /// Copy selected entries from source panel to dest path.
  ///
  /// [overwriteCallback] is called when a destination file already exists.
  /// It receives the file name and should return:
  ///   'overwrite' — overwrite the existing file
  ///   'rename'    — auto-rename (add "copy N" suffix)
  ///   'skip'      — skip this file
  ///   null        — cancel entire operation
  /// Queues a copy/move request so independent panel operations can run in
  /// parallel while overlapping resources remain serialized.
  Future<TransferProgress> copy({
    required StorageProvider sourceProvider,
    required List<FileEntry> entries,
    required StorageProvider destProvider,
    required String destPath,
    bool isMove = false,
    bool publishCompletion = true,
    Future<String?> Function(String fileName)? overwriteCallback,
    CancelToken? operationCancelToken,
  }) async {
    if (entries.isEmpty) {
      return TransferProgress(
        operation: isMove ? TransferOperation.move : TransferOperation.copy,
        state: TransferState.completed,
      );
    }
    final verifyCopies = await _copyVerificationEnabled();
    // Internal callers (move/paste) use _copyNow to avoid nested queue jobs.
    final claims = <ResourceClaim>[
      ...entries.map(
        (entry) => ResourceClaim(
          resource: OperationResourceKey(
            providerId: _operationProviderId(sourceProvider),
            path: entry.path,
            caseSensitive: !Platform.isWindows,
          ),
          access: isMove ? ResourceAccess.write : ResourceAccess.read,
          scope: entry.isDirectory ? ResourceScope.subtree : ResourceScope.self,
        ),
      ),
      ResourceClaim(
        resource: OperationResourceKey(
          providerId: _operationProviderId(destProvider),
          path: destPath,
          caseSensitive: !Platform.isWindows,
        ),
        access: ResourceAccess.write,
        scope: ResourceScope.subtree,
      ),
    ];
    final operationId = 'transfer-${DateTime.now().microsecondsSinceEpoch}';
    _scheduledOperationIds.add(operationId);
    _publishQueuedProgress(
      isMove ? TransferOperation.move : TransferOperation.copy,
      entries.length,
    );
    late TransferProgress operationResult;
    final handle = _operationScheduler.submit(
      OperationJob(
        id: operationId,
        type: isMove ? OperationType.move : OperationType.copy,
        label: isMove ? 'Taşıma' : 'Kopyalama',
        source: entries.map((entry) => entry.path).join('\n'),
        target: destPath,
        sourceProviderId: _operationProviderId(sourceProvider),
        targetProviderId: _operationProviderId(destProvider),
        claims: claims,
        run: (executionContext) async {
          final token = operationCancelToken ?? CancelToken();
          token.operationId ??= operationId;
          final watcher = Timer.periodic(const Duration(milliseconds: 100), (
            _,
          ) {
            if (executionContext.isCancelled) token.cancel();
          });
          try {
            operationResult = await _copyNow(
              sourceProvider: sourceProvider,
              entries: entries,
              destProvider: destProvider,
              destPath: destPath,
              isMove: isMove,
              publishCompletion: publishCompletion,
              overwriteCallback: overwriteCallback,
              operationCancelToken: token,
              verifyCopies: verifyCopies,
              onProgress: executionContext.reportProgress,
            );
          } finally {
            watcher.cancel();
          }
        },
      ),
    );
    final snapshot = await handle.completion;
    _scheduledOperationIds.remove(operationId);
    if (snapshot.state == OperationJobState.cancelled) {
      return TransferProgress(
        operation: isMove ? TransferOperation.move : TransferOperation.copy,
        state: TransferState.cancelled,
      );
    }
    if (snapshot.state == OperationJobState.failed &&
        snapshot.error.toString().isNotEmpty) {
      return TransferProgress(
        operation: isMove ? TransferOperation.move : TransferOperation.copy,
        state: TransferState.failed,
        error: snapshot.error,
      );
    }
    return operationResult;
  }

  Future<TransferProgress> _copyNow({
    required StorageProvider sourceProvider,
    required List<FileEntry> entries,
    required StorageProvider destProvider,
    required String destPath,
    bool isMove = false,
    bool publishCompletion = true,
    Future<String?> Function(String fileName)? overwriteCallback,
    CancelToken? operationCancelToken,
    required bool verifyCopies,
    void Function(_TransferPlan plan)? onPlanPrepared,
    OperationProgressReporter? onProgress,
  }) async {
    final operation = isMove ? TransferOperation.move : TransferOperation.copy;
    final progress = ref.read(operationProgressProvider.notifier);
    if (entries.isEmpty) {
      final result = TransferProgress(
        operation: operation,
        state: TransferState.completed,
      );
      if (publishCompletion) progress.setProgress(result);
      return result;
    }
    destProvider = await _destinationProviderForTransfer(destProvider);
    final cancelToken = operationCancelToken ?? CancelToken();
    final pauseToken = cancelToken.pauseToken ?? PauseToken();
    cancelToken.pauseToken = pauseToken;
    _activeTokens.add(cancelToken);
    _activePauseTokens.add(pauseToken);
    // No blocking "preparing" state: source discovery for every selected root
    // starts immediately and runs concurrently with the transfer. The first
    // discovered leaf is copied without waiting for the rest of the tree.
    //
    // The destination guard runs first because a plan delivers leaves without
    // waiting for its walk: a root that lies inside the source would otherwise
    // be descended into before the walk could reject it.
    for (final entry in entries) {
      final targetPath = destProvider.joinPath(
        destProvider.normalizePath(destPath),
        entry.name,
      );
      try {
        await _guardTransferTarget(
          sourceProvider: sourceProvider,
          destProvider: destProvider,
          source: entry,
          targetPath: targetPath,
        );
      } catch (error) {
        final result = TransferProgress(
          operation: operation,
          state: cancelToken.isCancelled
              ? TransferState.cancelled
              : TransferState.failed,
          error: cancelToken.isCancelled ? null : error.toString(),
        );
        progress.setProgress(result);
        _activeTokens.remove(cancelToken);
        _activePauseTokens.remove(pauseToken);
        return result;
      }
    }
    // Independent roots are discovered side by side so a second drive or a
    // folder next to a file never queues behind the first one.
    final started = await StreamingTransferPlan.startAll(
      sourceProvider,
      [for (final entry in entries) (entry.path, entry)],
      concurrency: _leafTransferConcurrency(sourceProvider, sourceProvider),
      inventoryService: _inventoryService,
      cancelToken: cancelToken,
      skipSymbolicLinks: !destProvider.supports(ProviderCapability.symlinks),
      onProgress: (inventoryProgress) {
        progress.setProgress(
          TransferProgress(
            operation: operation,
            state: TransferState.inProgress,
            isPreparing: true,
            currentFile: FileEntry(
              name: 'Taranıyor: ${inventoryProgress.currentPath}',
              path: inventoryProgress.currentPath,
              isDirectory: true,
            ),
            filesTransferred: inventoryProgress.filesDiscovered,
            totalFiles: inventoryProgress.entriesDiscovered,
            overallBytesTransferred: inventoryProgress.bytesDiscovered,
            overallTotalBytes: inventoryProgress.bytesDiscovered,
          ),
        );
      },
    );
    final plans = <String, StreamingTransferPlan>{
      for (var index = 0; index < entries.length; index++)
        if (started[index] != null) entries[index].path: started[index]!,
    };

    late final _ResolvedRecoveryTargets resolvedTargets;
    try {
      resolvedTargets = await _resolveRecoveryTargets(
        entries: entries,
        sourceProvider: sourceProvider,
        destProvider: destProvider,
        destPath: destPath,
        overwriteCallback: overwriteCallback,
      );
    } catch (error) {
      final result = TransferProgress(
        operation: operation,
        state: cancelToken.isCancelled
            ? TransferState.cancelled
            : TransferState.failed,
        error: cancelToken.isCancelled ? null : error.toString(),
      );
      progress.setProgress(result);
      _activeTokens.remove(cancelToken);
      _activePauseTokens.remove(pauseToken);
      return result;
    }
    if (resolvedTargets.cancelled) {
      final result = TransferProgress(
        operation: operation,
        state: TransferState.cancelled,
      );
      progress.setProgress(result);
      _activeTokens.remove(cancelToken);
      _activePauseTokens.remove(pauseToken);
      return result;
    }
    final activeEntries = entries
        .where(
          (entry) => resolvedTargets.targetsBySource.containsKey(entry.path),
        )
        .toList(growable: false);

    final activePlans = <String, StreamingTransferPlan>{
      for (final entry in activeEntries)
        if (plans[entry.path] != null) entry.path: plans[entry.path]!,
    };
    onPlanPrepared?.call(_TransferPlan.fromStreaming(activePlans));

    // Totals are unknown until the source walk finishes, so the batch total
    // grows while the transfer runs instead of blocking it beforehand.
    var overallTotalBytes = 0;
    var totalFiles = 0;
    void refreshTotalsFromPlan() {
      var bytes = 0;
      var files = 0;
      for (final plan in activePlans.values) {
        bytes += plan.discoveredBytes;
        files += plan.discoveredFiles;
      }
      if (bytes > overallTotalBytes) overallTotalBytes = bytes;
      if (files > totalFiles) totalFiles = files;
    }

    // Discovery and transfer overlap on purpose: a slow tree walk must never
    // delay the first byte, and the completion state must never wait for it.
    // A failed source walk is reported by the copy loop itself; this awaits the
    // same futures only to refresh totals, so its errors are swallowed here.
    unawaited(
      Future.wait(
        activePlans.values.map((plan) => plan.walkDone),
      ).then((_) => refreshTotalsFromPlan()).catchError((Object _) {}),
    );
    var overallBytesTransferred = 0;
    onProgress?.call(
      transferredBytes: overallBytesTransferred,
      totalBytes: overallTotalBytes,
    );
    var operationFailed = isMove && resolvedTargets.skippedCount > 0;
    String? operationError = operationFailed
        ? 'One or more entries were skipped.'
        : null;
    final transferredByPath = <String, int>{};
    final completedPaths = <String>{};
    final rateTracker = TransferRateTracker();
    rateTracker.addSample(0);
    FileEntry? lastCurrentFile;
    var lastCurrentBytes = 0;
    var lastCurrentTotal = 0;
    var latestSpeed = 0.0;
    var lastProgressPublishMs = 0;
    String? lastPublishedStage;
    TransferVerificationResult? verificationResult;
    PermissionRecoveryRequest? permissionRecovery;
    String? operationWarning;

    // While the transfer runs, the destination panel is updated with the
    // entries the operation produced instead of being re-listed. A full
    // `refresh` re-read the whole directory (and re-sorted and re-rendered every
    // row) once a minute, which is what made the window stutter on large
    // folders. Nothing is refreshed here: the transferred paths are known, so
    // they are inserted directly. The caller refreshes once when the operation
    // is over.
    final panelsNotifier = ref.read(panelWorkspaceProvider.notifier);
    void publishToPanels(List<FileEntry> entries) {
      if (entries.isEmpty) return;
      try {
        final workspace = ref.read(panelWorkspaceProvider);
        for (final panelId in workspace.panelOrder) {
          if (!workspace.panels.containsKey(panelId)) continue;
          final currentPath = workspace.panel(panelId).activeTab.currentPath;
          // Only a panel showing exactly the destination directory can take the
          // entry as a row; a panel inside the tree needs a real listing.
          if (!_isSameDirectoryPath(
            provider: destProvider,
            a: destPath,
            b: currentPath,
          )) {
            continue;
          }
          panelsNotifier.upsertEntries(panelId, entries);
        }
      } catch (error) {
        debugPrint('Live panel update failed: $error');
      }
    }

    progress.setProgress(
      TransferProgress(
        operation: operation,
        state: TransferState.inProgress,
        overallTotalBytes: overallTotalBytes,
        totalFiles: totalFiles,
      ),
    );

    for (var i = 0; i < activeEntries.length; i++) {
      if (cancelToken.isCancelled) break;

      final entry = activeEntries[i];
      final plan = activePlans[entry.path];
      final dirName = destProvider.normalizePath(destPath);
      final destEntryPath = resolvedTargets.targetsBySource[entry.path]!;
      final destinationCreatedByOperation = !resolvedTargets
          .overwrittenTargetPaths
          .contains(destEntryPath);

      try {
        await _guardTransferTarget(
          sourceProvider: sourceProvider,
          destProvider: destProvider,
          source: entry,
          targetPath: destEntryPath,
        );
      } catch (error) {
        operationFailed = true;
        operationError ??= error.toString();
        verificationResult ??= TransferVerificationResult(
          status: TransferVerificationStatus.failed,
          expectedFiles: totalFiles,
          verifiedFiles: completedPaths.length,
          detail: error.toString().split('\n').first,
        );
        break;
      }

      FileEntry? activeFile = entry.isDirectory ? null : entry;
      var activeFileCompleted = false;
      var previousProviderBytes = 0;

      progress.setProgress(
        TransferProgress(
          operation: operation,
          state: TransferState.inProgress,
          currentFile: activeFile ?? entry,
          totalBytes: activeFile?.size ?? 0,
          overallBytesTransferred: overallBytesTransferred,
          overallTotalBytes: overallTotalBytes,
          filesTransferred: completedPaths.length,
          totalFiles: totalFiles,
          speed: latestSpeed,
        ),
      );

      _TargetTransaction? targetTransaction;
      try {
        targetTransaction = await _beginTargetTransaction(
          provider: destProvider,
          targetPath: destEntryPath,
          targetExists: !destinationCreatedByOperation,
        );
        if (plan != null && !plan.isWalkComplete) {
          // The source walk issues are reported before a single byte lands, so
          // an unresolvable tree never leaves a half-copied destination.
          await plan.walkDone;
        }
        // Selected files and links are queued without a walk, so their own
        // source issues are checked here rather than through the inventory.
        final sourceIssues = [
          ...?plan?.inventory?.issues,
          // A move deletes its source, so an entry it would leave out must
          // stop it before a byte lands instead of being lost with the source.
          if (isMove && plan != null)
            for (final skip in plan.skipped)
              FileTreeInventoryIssue(
                relativePath: entry.isDirectory ? skip.relativePath : '',
                type: FileTreeInventoryIssueType.unreadable,
                message: 'taşınamaz, ${skip.reason}',
                errorCode: null,
              ),
          if (plan != null && !entry.isDirectory)
            for (final leaf in plan.leaves)
              if (leaf.symlink &&
                  (leaf.symlinkTarget == null ||
                      leaf.symlinkTarget!.isEmpty ||
                      // A link the provider still describes with the target the
                      // caller passed in was never resolved by the provider, so
                      // its target is unverified.
                      (leaf.symlinkTarget == entry.symlinkTarget &&
                          sourceProvider is! LocalProvider)))
                FileTreeInventoryIssue(
                  relativePath: '',
                  type: FileTreeInventoryIssueType.unreadable,
                  message: sourceProvider is LocalProvider
                      ? 'Symbolic link hedefi güvenli biçimde çözülemedi.'
                      : 'Symbolic link cannot be resolved safely by '
                            '${sourceProvider.displayName}.',
                  errorCode: null,
                ),
        ];
        if (sourceIssues.isNotEmpty) {
          final first = sourceIssues.first;
          // The report names the provider path, not only the relative one, so
          // the user can act on the exact entry that blocked the transfer.
          final blockedPath = first.relativePath.isEmpty
              ? entry.path
              : sourceProvider.joinPath(entry.path, first.relativePath);
          throw StateError(
            'Kaynak içerik taranamadı; hiçbir dosya kopyalanmadı. '
            '$blockedPath: ${first.message}',
          );
        }
        final preparedVerifications = verifyCopies || isMove
            ? await _verificationService.prepareSources(
                _verificationExpectationsForEntry(
                  sourceProvider: sourceProvider,
                  destProvider: destProvider,
                  entry: entry,
                  destEntryPath: destEntryPath,
                  plan: plan,
                ),
                cancelToken: cancelToken,
              )
            : null;
        final stream = entry.isDirectory && !entry.symlink && plan != null
            ? _copyDirectoryFromStreamingPlan(
                sourceProvider: sourceProvider,
                destProvider: destProvider,
                destRoot: destEntryPath,
                plan: plan,
                cancelToken: cancelToken,
              )
            : _transferLeaf(
                sourceProvider: sourceProvider,
                destProvider: destProvider,
                source: entry,
                targetPath: destEntryPath,
                cancelToken: cancelToken,
              );

        final copyWatch = Stopwatch()..start();
        await for (final providerProgress in stream) {
          var currentFile = providerProgress.currentFile;
          if (currentFile == null && !entry.isDirectory) {
            currentFile = entry;
          } else if (currentFile == null && providerProgress.totalBytes > 0) {
            // Streaming plan progress is already attributed to its own leaf;
            // an unattributed update keeps the last known file.
            final startsNextFile =
                activeFile == null ||
                activeFileCompleted ||
                providerProgress.bytesTransferred < previousProviderBytes;
            if (!startsNextFile) currentFile = activeFile;
          }

          if (currentFile != null &&
              (!currentFile.isDirectory || currentFile.symlink)) {
            activeFile = currentFile;
            final currentTotal = providerProgress.totalBytes > 0
                ? providerProgress.totalBytes
                : currentFile.size;
            var currentBytes = providerProgress.bytesTransferred;
            if (currentTotal > 0 && currentBytes > currentTotal) {
              currentBytes = currentTotal;
            }
            if (currentBytes < 0) currentBytes = 0;

            final previous = transferredByPath[currentFile.path] ?? 0;
            if (currentBytes > previous) {
              overallBytesTransferred += currentBytes - previous;
              transferredByPath[currentFile.path] = currentBytes;
            }

            if (providerProgress.state == TransferState.completed) {
              final completedBytes = currentTotal > 0
                  ? currentTotal
                  : currentBytes;
              final tracked = transferredByPath[currentFile.path] ?? 0;
              if (completedBytes > tracked) {
                overallBytesTransferred += completedBytes - tracked;
                transferredByPath[currentFile.path] = completedBytes;
              }
              final newlyCompleted = completedPaths.add(currentFile.path);
              activeFileCompleted = true;
              if (newlyCompleted && destEntryPath != null) {
                publishToPanels([
                  currentFile.copyWith(
                    path: destEntryPath,
                    name: destProvider.basename(destEntryPath),
                  ),
                ]);
              }
            } else if (providerProgress.totalBytes > 0) {
              activeFileCompleted = false;
            }

            lastCurrentFile = currentFile;
            lastCurrentBytes = currentBytes;
            lastCurrentTotal = currentTotal;
            previousProviderBytes = providerProgress.bytesTransferred;
          }

          // The walk runs concurrently, so the batch total grows while bytes
          // arrive; discovered bytes are real transfers, never extra.
          refreshTotalsFromPlan();
          if (overallBytesTransferred > overallTotalBytes &&
              overallTotalBytes > 0) {
            overallBytesTransferred = overallTotalBytes;
          }
          latestSpeed = rateTracker.addSample(
            overallBytesTransferred,
            timestamp: providerProgress.timestamp,
          );
          onProgress?.call(
            transferredBytes: overallBytesTransferred,
            totalBytes: overallTotalBytes,
          );

          final isTerminal =
              providerProgress.state == TransferState.completed ||
              providerProgress.state == TransferState.failed ||
              providerProgress.state == TransferState.cancelled;
          final nowMs = DateTime.now().millisecondsSinceEpoch;
          // A stage change (server publishing, verifying) is published at
          // once: it is followed by silence, so a throttled one would leave
          // the user looking at a frozen 100 %.
          final stageChanged = providerProgress.stage != lastPublishedStage;
          if (isTerminal ||
              stageChanged ||
              nowMs - lastProgressPublishMs >= 50) {
            lastProgressPublishMs = nowMs;
            lastPublishedStage = providerProgress.stage;
            progress.setProgress(
              providerProgress.copyWith(
                operation: operation,
                state: providerProgress.state == TransferState.completed
                    ? TransferState.inProgress
                    : providerProgress.state,
                currentFile: currentFile ?? activeFile ?? entry,
                bytesTransferred: lastCurrentBytes,
                totalBytes: lastCurrentTotal,
                overallBytesTransferred: overallBytesTransferred,
                overallTotalBytes: overallTotalBytes,
                filesTransferred: completedPaths.length,
                totalFiles: totalFiles,
                speed: latestSpeed,
              ),
            );
          }
          final providerWarning = providerProgress.verification?.detail;
          if (providerProgress.state == TransferState.completed &&
              providerWarning != null &&
              providerWarning.isNotEmpty) {
            operationWarning = providerWarning;
          }
          if (providerProgress.state == TransferState.failed) {
            operationFailed = true;
            operationError ??= providerProgress.error;
            if (providerProgress.error != null) {
              await _recordRemoteSizeLimitFailure(
                destProvider,
                providerProgress.error!,
              );
            }
            final code = providerProgress.errorCode;
            if (code == 1 || code == 5 || code == 13) {
              throw StorageException(
                providerProgress.error ?? 'Access denied',
                code: StorageException.accessDenied,
                path: destEntryPath,
              );
            }
            throw StateError(providerProgress.error ?? 'Transfer failed');
          }
        }
        copyWatch.stop();
        debugPrint(
          'TRANSFER COPY FINISHED: source=${entry.path}, target=$destEntryPath, '
          'elapsedMs=${copyWatch.elapsedMilliseconds}',
        );
        final verificationWatch = Stopwatch()..start();
        debugPrint(
          'TRANSFER VERIFICATION START: kind=${verifyCopies
              ? 'copy-tree'
              : isMove
              ? 'move-safety'
              : 'disabled'}, '
          'target=$destEntryPath',
        );
        if (verifyCopies || isMove) {
          progress.setProgress(
            TransferProgress(
              operation: operation,
              state: TransferState.inProgress,
              currentFile: lastCurrentFile ?? entry,
              bytesTransferred: lastCurrentBytes,
              totalBytes: lastCurrentTotal,
              overallBytesTransferred: overallBytesTransferred,
              overallTotalBytes: overallTotalBytes,
              filesTransferred: completedPaths.length,
              totalFiles: totalFiles,
              stage: verificationStageLabel,
              phase: TransferPhase.verifying,
            ),
          );
        }
        // A single selected file is verified as one logical item; the tree
        // check only applies to directory roots, whose relative layout matters.
        final verification = verifyCopies && entry.isDirectory
            ? await _verificationService.verifyEntryTree(
                targetProvider: destProvider,
                targetRootPath: destEntryPath,
                expectedRootIsDirectory: true,
                expectedItems: [...?plan?.directories, ...?plan?.manifestFiles],
                preparedFiles: preparedVerifications!,
                cancelToken: cancelToken,
              )
            : verifyCopies
            ? await _verificationService.verifyTargets(
                preparedVerifications!,
                cancelToken: cancelToken,
              )
            : isMove
            ? await _verificationService.verifyTargets(
                preparedVerifications!,
                cancelToken: cancelToken,
              )
            : null;
        verificationWatch.stop();
        debugPrint(
          'TRANSFER VERIFICATION FINISHED: target=$destEntryPath, '
          'elapsedMs=${verificationWatch.elapsedMilliseconds}, '
          'verified=${verification?.isVerified ?? 'not-requested'}',
        );
        if (verification != null && !verification.isVerified) {
          verificationResult = verification.toTransferResult(
            expectedFiles: totalFiles,
          );
          throw StateError(
            'Hedef mantıksal dosya sayısı doğrulaması başarısız: '
            '${verification.failures.map((failure) => failure.reason).join('; ')}',
          );
        }
        final commitWarning = await _commitTargetTransaction(targetTransaction);
        if (commitWarning != null) operationWarning = commitWarning;
      } catch (error) {
        await _recordRemoteSizeLimitFailure(destProvider, error);
        operationFailed = true;
        operationError ??= error.toString();
        verificationResult ??= TransferVerificationResult(
          status: TransferVerificationStatus.failed,
          expectedFiles: totalFiles,
          verifiedFiles: completedPaths.length,
          detail: error.toString().split('\n').first,
        );
        final recovery = _recoveryForTransfer(
          error: error,
          sourceProvider: sourceProvider,
          destProvider: destProvider,
          sourcePaths: resolvedTargets.sourcePaths,
          destinationPath: dirName,
          isMove: isMove,
          targetPaths: resolvedTargets.targetPaths,
        );
        permissionRecovery ??= recovery;
        try {
          // No transaction means the backup itself failed: the existing
          // target was never touched, so there is nothing to roll back.
          if (targetTransaction != null) {
            await _rollbackTargetTransaction(targetTransaction);
          }
        } catch (rollbackError) {
          operationError =
              '$operationError; geri alma başarısız: $rollbackError';
        }

        progress.setProgress(
          TransferProgress(
            operation: operation,
            state: TransferState.failed,
            error: error.toString(),
            currentFile: activeFile ?? entry,
            bytesTransferred: lastCurrentBytes,
            totalBytes: lastCurrentTotal,
            overallBytesTransferred: overallBytesTransferred,
            overallTotalBytes: overallTotalBytes,
            filesTransferred: completedPaths.length,
            totalFiles: totalFiles,
            speed: latestSpeed,
            permissionRecovery: recovery,
          ),
        );
      }
    }

    final finalState = cancelToken.isCancelled
        ? TransferState.cancelled
        : operationFailed
        ? TransferState.failed
        : TransferState.completed;
    if (finalState == TransferState.completed) {
      overallBytesTransferred = overallTotalBytes;
    }
    onProgress?.call(
      transferredBytes: overallBytesTransferred,
      totalBytes: overallTotalBytes,
    );
    final verificationDetail = [
      if (isMove && !verifyCopies)
        'Taşıma güvenlik kontrolü tamamlandı; içerik doğrulaması kapalı.',
      ?operationWarning,
      ?_skippedNotice(entries, activePlans),
    ].join(' ');
    final result = TransferProgress(
      operation: operation,
      state: finalState,
      currentFile: lastCurrentFile,
      bytesTransferred: lastCurrentBytes,
      totalBytes: lastCurrentTotal,
      overallBytesTransferred: overallBytesTransferred,
      overallTotalBytes: overallTotalBytes,
      filesTransferred: completedPaths.length,
      totalFiles: totalFiles,
      speed: latestSpeed,
      error: operationError,
      permissionRecovery: permissionRecovery,
      verification: finalState == TransferState.completed
          ? TransferVerificationResult(
              status: verifyCopies || isMove
                  ? TransferVerificationStatus.verified
                  : TransferVerificationStatus.notRequested,
              expectedFiles: totalFiles,
              verifiedFiles: totalFiles,
              detail: verificationDetail.isEmpty ? null : verificationDetail,
            )
          : verificationResult,
    );
    progress.setProgress(
      finalState == TransferState.completed && !publishCompletion
          ? result.copyWith(state: TransferState.inProgress)
          : result,
    );

    _activeTokens.remove(cancelToken);
    _activePauseTokens.remove(pauseToken);
    return result;
  }

  /// Move entries by count-verified copy followed by source deletion.
  ///
  /// Even on the same volume we deliberately avoid a destructive native
  /// rename: the complete target's logical file count is verified before the
  /// first source path is removed.
  Future<TransferProgress> move({
    required StorageProvider sourceProvider,
    required List<FileEntry> entries,
    required StorageProvider destProvider,
    required String destPath,
    CancelToken? operationCancelToken,
  }) async {
    if (entries.isEmpty) {
      return TransferProgress(
        operation: TransferOperation.move,
        state: TransferState.completed,
      );
    }
    final verifyCopies = await _copyVerificationEnabled();
    final claims = <ResourceClaim>[
      ...entries.map(
        (entry) => ResourceClaim(
          resource: OperationResourceKey(
            providerId: _operationProviderId(sourceProvider),
            path: entry.path,
            caseSensitive: !Platform.isWindows,
          ),
          access: ResourceAccess.write,
          scope: entry.isDirectory ? ResourceScope.subtree : ResourceScope.self,
        ),
      ),
      ResourceClaim(
        resource: OperationResourceKey(
          providerId: _operationProviderId(destProvider),
          path: destPath,
          caseSensitive: !Platform.isWindows,
        ),
        access: ResourceAccess.write,
        scope: ResourceScope.subtree,
      ),
    ];
    final operationId = 'move-${DateTime.now().microsecondsSinceEpoch}';
    _scheduledOperationIds.add(operationId);
    _publishQueuedProgress(TransferOperation.move, entries.length);
    late TransferProgress result;
    final handle = _operationScheduler.submit(
      OperationJob(
        id: operationId,
        type: OperationType.move,
        label: 'Taşıma',
        source: entries.map((entry) => entry.path).join('\n'),
        target: destPath,
        sourceProviderId: _operationProviderId(sourceProvider),
        targetProviderId: _operationProviderId(destProvider),
        claims: claims,
        run: (context) async {
          final token = operationCancelToken ?? CancelToken();
          token.operationId ??= operationId;
          final watcher = Timer.periodic(const Duration(milliseconds: 100), (
            _,
          ) {
            if (context.isCancelled) token.cancel();
          });
          try {
            result = await _moveNow(
              sourceProvider: sourceProvider,
              entries: entries,
              destProvider: destProvider,
              destPath: destPath,
              operationCancelToken: token,
              verifyCopies: verifyCopies,
              onProgress: context.reportProgress,
            );
          } finally {
            watcher.cancel();
          }
        },
      ),
    );
    final snapshot = await handle.completion;
    _scheduledOperationIds.remove(operationId);
    if (snapshot.state == OperationJobState.cancelled) {
      return TransferProgress(
        operation: TransferOperation.move,
        state: TransferState.cancelled,
      );
    }
    if (snapshot.state == OperationJobState.failed) {
      return TransferProgress(
        operation: TransferOperation.move,
        state: TransferState.failed,
        error: snapshot.error,
      );
    }
    return result;
  }

  Future<TransferProgress> _moveNow({
    required StorageProvider sourceProvider,
    required List<FileEntry> entries,
    required StorageProvider destProvider,
    required String destPath,
    CancelToken? operationCancelToken,
    required bool verifyCopies,
    OperationProgressReporter? onProgress,
  }) async {
    if (entries.isEmpty) {
      return TransferProgress(
        operation: TransferOperation.move,
        state: TransferState.completed,
      );
    }
    final progress = ref.read(operationProgressProvider.notifier);
    final copyResult = await _copyNow(
      sourceProvider: sourceProvider,
      entries: entries,
      destProvider: destProvider,
      destPath: destPath,
      isMove: true,
      publishCompletion: false,
      operationCancelToken: operationCancelToken,
      verifyCopies: verifyCopies,
      onProgress: onProgress,
    );
    if (copyResult.state != TransferState.completed ||
        (operationCancelToken?.isCancelled ?? false)) {
      progress.setProgress(copyResult);
      return copyResult;
    }

    final deletion = await _deleteMovedSources(
      sourceProvider: sourceProvider,
      entries: entries,
      cancelToken: operationCancelToken,
    );
    if (deletion != null) {
      final deleteProgress = ref.read(operationProgressProvider);
      final failed = copyResult.copyWith(
        state: TransferState.failed,
        error: deletion.message,
        permissionRecovery: deletion.deleteThrew
            ? deleteProgress?.permissionRecovery
            : null,
      );
      progress.setProgress(failed);
      return failed;
    }
    progress.setProgress(copyResult);
    return copyResult;
  }

  /// The single source deletion of a move (AGENTS.md §3A): single-panel and
  /// multi-panel moves both delete their sources here, after every target
  /// was verified. A local source is checked against its manifest before it
  /// is deleted; afterwards no selected root may still exist. Returns null on
  /// success, otherwise why the source was kept.
  Future<({String message, bool deleteThrew})?> _deleteMovedSources({
    required StorageProvider sourceProvider,
    required List<FileEntry> entries,
    CancelToken? cancelToken,
  }) async {
    // Move deletes sources by re-walking the source tree; that check needs the
    // finished manifest, and the copy outlives this call, so it is re-derived
    // from a fresh inventory of every selected root.
    final completePlan = <String, _EntryTransferPlan>{};
    for (final entry in entries) {
      completePlan[entry.path] = await _measureEntryPlan(
        sourceProvider,
        entry,
        cancelToken: cancelToken,
      );
    }
    final sourcePlan = _TransferPlan(completePlan);

    try {
      if (sourceProvider is LocalProvider) {
        await _deleteLocalMoveSources(
          provider: sourceProvider,
          entries: entries,
          plan: sourcePlan,
          cancelToken: cancelToken,
        );
      } else {
        await _deleteNow(
          provider: sourceProvider,
          entries: entries,
          wipe: false,
          operationCancelToken: cancelToken,
        );
      }
    } catch (error) {
      return (
        message: 'Hedef doğrulandı fakat kaynak silinemedi: $error',
        deleteThrew: true,
      );
    }

    for (final entry in entries) {
      if (await sourceProvider.exists(entry.path)) {
        return (
          message:
              'Taşıma doğrulaması başarısız: kaynak hâlâ mevcut: '
              '${entry.path}',
          deleteThrew: false,
        );
      }
    }
    return null;
  }

  Future<void> _deleteLocalMoveSources({
    required LocalProvider provider,
    required List<FileEntry> entries,
    required _TransferPlan plan,
    CancelToken? cancelToken,
  }) async {
    for (final root in entries) {
      final rootPlan = plan.roots[root.path];
      if (rootPlan == null) throw StateError('Original move plan is missing.');
      await _verifyLocalMoveSourceUnchanged(provider, root, rootPlan);
      final files = [
        ...rootPlan.manifestFiles,
      ]..sort((a, b) => b.relativePath.length.compareTo(a.relativePath.length));
      for (final item in files) {
        if (cancelToken?.isCancelled ?? false) {
          throw StateError('Move cancelled.');
        }
        final current = await provider.stat(item.sourcePath);
        final expectedLink = item.type == FileTreeEntryType.symbolicLink;
        if (current.symlink != expectedLink ||
            (!expectedLink &&
                (current.isDirectory ||
                    current.size != item.size ||
                    current.modified != item.modified)) ||
            (expectedLink &&
                current.symlinkTarget != item.symbolicLinkTarget)) {
          throw StateError(
            'Source changed after target verification: ${item.sourcePath}',
          );
        }
        await provider.delete(item.sourcePath);
      }
      if (!root.symlink && root.isDirectory) {
        final directories = [...rootPlan.directories]
          ..sort(
            (a, b) => b.relativePath.length.compareTo(a.relativePath.length),
          );
        for (final directory in directories) {
          if (cancelToken?.isCancelled ?? false) {
            throw StateError('Move cancelled.');
          }
          await provider.deleteEmptyDirectory(directory.sourcePath);
        }
        await provider.deleteEmptyDirectory(root.path);
      }
    }
  }

  Future<void> _verifyLocalMoveSourceUnchanged(
    LocalProvider provider,
    FileEntry root,
    _EntryTransferPlan plan,
  ) async {
    final inventory = await _inventoryService.scan(
      provider,
      root.path,
      options: const FileTreeInventoryOptions(followSymbolicLinks: false),
    );
    if (!inventory.isComplete) {
      throw StateError(
        'Source changed after target verification: cannot rescan ${root.path}',
      );
    }
    final expected = <String, FileTreeInventoryItem>{
      for (final item in [...plan.directories, ...plan.manifestFiles])
        item.relativePath: item,
    };
    final actual = inventory.byRelativePath;
    if (expected.length != actual.length ||
        !expected.keys.toSet().containsAll(actual.keys)) {
      throw StateError(
        'Source changed after target verification: ${root.path}',
      );
    }
    for (final entry in expected.entries) {
      final current = actual[entry.key];
      if (current == null ||
          current.type != entry.value.type ||
          (current.type == FileTreeEntryType.file &&
              (current.size != entry.value.size ||
                  current.modified != entry.value.modified)) ||
          (current.type == FileTreeEntryType.symbolicLink &&
              current.symbolicLinkTarget != entry.value.symbolicLinkTarget)) {
        throw StateError(
          'Source changed after target verification: ${root.path}',
        );
      }
    }
  }

  /// Queues a delete request so independent panel operations can run in
  /// parallel while overlapping resources remain serialized.
  Future<void> delete({
    required StorageProvider provider,
    required List<FileEntry> entries,
    bool hideProgress = false,
    bool wipe = false,
    CancelToken? operationCancelToken,
  }) async {
    if (entries.isEmpty) return;

    if (hideProgress) {
      for (final entry in entries) {
        if (operationCancelToken?.isCancelled ?? false) return;
        if (wipe) await _wipeFile(provider, entry.path);
        await provider.delete(entry.path);
      }
      return;
    }

    final claims = <ResourceClaim>[
      for (final entry in entries)
        ResourceClaim(
          resource: OperationResourceKey(
            providerId: _operationProviderId(provider),
            path: entry.path,
            caseSensitive: !Platform.isWindows,
          ),
          access: ResourceAccess.write,
          scope: entry.isDirectory ? ResourceScope.subtree : ResourceScope.self,
        ),
    ];
    final operationId = 'delete-${DateTime.now().microsecondsSinceEpoch}';
    _scheduledOperationIds.add(operationId);
    _publishQueuedProgress(TransferOperation.delete, entries.length);
    final progress = ref.read(operationProgressProvider.notifier);
    final handle = _operationScheduler.submit(
      OperationJob(
        id: operationId,
        type: OperationType.delete,
        label: 'Silme',
        source: entries.map((entry) => entry.path).join('\n'),
        claims: claims,
        run: (executionContext) async {
          final token = operationCancelToken ?? CancelToken();
          token.operationId ??= operationId;
          final watcher = Timer.periodic(const Duration(milliseconds: 100), (
            _,
          ) {
            if (executionContext.isCancelled) token.cancel();
          });
          try {
            await _deleteNow(
              provider: provider,
              entries: entries,
              wipe: wipe,
              operationCancelToken: token,
              onProgress: executionContext.reportProgress,
            );
            executionContext.throwIfCancelled();
          } finally {
            watcher.cancel();
          }
        },
      ),
    );
    final snapshot = await handle.completion;
    _scheduledOperationIds.remove(operationId);
    if (snapshot.state == OperationJobState.cancelled) {
      progress.setProgress(
        TransferProgress(
          operation: TransferOperation.delete,
          state: TransferState.cancelled,
        ),
      );
      return;
    }
    if (snapshot.state == OperationJobState.failed &&
        snapshot.error.toString().isNotEmpty) {
      throw Exception(snapshot.error);
    }
  }

  Future<void> _deleteNow({
    required StorageProvider provider,
    required List<FileEntry> entries,
    required bool wipe,
    CancelToken? operationCancelToken,
    OperationProgressReporter? onProgress,
  }) async {
    final progress = ref.read(operationProgressProvider.notifier);
    late final _DeletePlan deletePlan;
    try {
      deletePlan = await _buildDeletePlan(provider, entries);
    } catch (error) {
      final recovery = PermissionRecoveryPolicy.recoveryRequest(
        provider: provider,
        error: error,
        operation: PermissionRecoveryOperation.delete,
        sourcePaths: entries.map((entry) => entry.path).toList(),
      );
      progress.setProgress(
        TransferProgress(
          operation: TransferOperation.delete,
          state: TransferState.failed,
          error: error.toString(),
          permissionRecovery: recovery,
        ),
      );
      rethrow;
    }

    final targets = [...deletePlan.files, ...deletePlan.directories];
    final totalBytes = deletePlan.totalBytes;
    final totalItems = deletePlan.totalItems;
    final rateTracker = TransferRateTracker();
    rateTracker.addSample(0);
    var overallBytesDeleted = 0;
    var itemsDeleted = 0;
    var speed = 0.0;

    for (final entry in targets) {
      if (operationCancelToken?.isCancelled ?? false) {
        progress.setProgress(
          TransferProgress(
            operation: TransferOperation.delete,
            state: TransferState.cancelled,
            overallBytesTransferred: overallBytesDeleted,
            overallTotalBytes: totalBytes,
            filesTransferred: itemsDeleted,
            totalFiles: totalItems,
          ),
        );
        return;
      }
      progress.setProgress(
        TransferProgress(
          operation: TransferOperation.delete,
          state: TransferState.inProgress,
          currentFile: entry,
          totalBytes: entry.size,
          overallBytesTransferred: overallBytesDeleted,
          overallTotalBytes: totalBytes,
          filesTransferred: itemsDeleted,
          totalFiles: totalItems,
          speed: speed,
        ),
      );

      try {
        if (wipe && !entry.isDirectory) {
          await _wipeFile(provider, entry.path);
        }
        try {
          await provider.delete(entry.path);
        } on StorageException catch (error) {
          // Something else removed it after the plan was made, e.g. macOS
          // takes an AppleDouble `._name` file away with `name` on exFAT/FAT
          // disks. It is gone, which is what was asked.
          if (error.code != StorageException.notFound ||
              await provider.exists(entry.path)) {
            rethrow;
          }
        }
        overallBytesDeleted += entry.size;
        itemsDeleted++;
        speed = rateTracker.addSample(overallBytesDeleted);
        progress.setProgress(
          TransferProgress(
            operation: TransferOperation.delete,
            state: TransferState.inProgress,
            currentFile: entry,
            bytesTransferred: entry.size,
            totalBytes: entry.size,
            overallBytesTransferred: overallBytesDeleted,
            overallTotalBytes: totalBytes,
            filesTransferred: itemsDeleted,
            totalFiles: totalItems,
            speed: speed,
          ),
        );
        onProgress?.call(
          transferredBytes: overallBytesDeleted,
          totalBytes: totalBytes,
        );
      } catch (error) {
        final recovery = PermissionRecoveryPolicy.recoveryRequest(
          provider: provider,
          error: error,
          operation: PermissionRecoveryOperation.delete,
          sourcePaths: entries.map((item) => item.path).toList(),
        );
        progress.setProgress(
          TransferProgress(
            operation: TransferOperation.delete,
            state: TransferState.failed,
            error: error.toString(),
            currentFile: entry,
            overallBytesTransferred: overallBytesDeleted,
            overallTotalBytes: totalBytes,
            filesTransferred: itemsDeleted,
            totalFiles: totalItems,
            speed: speed,
            permissionRecovery: recovery,
          ),
        );
        throw Exception('Silme hatası: $error');
      }
    }

    progress.setProgress(
      TransferProgress(
        operation: TransferOperation.delete,
        state: TransferState.completed,
        overallBytesTransferred: totalBytes,
        overallTotalBytes: totalBytes,
        filesTransferred: totalItems,
        totalFiles: totalItems,
        speed: speed,
      ),
    );
  }

  Future<void> _wipeFile(StorageProvider provider, String path) async {
    try {
      final stat = await provider.stat(path);
      if (stat.isDirectory) {
        final children = await provider.list(
          path,
          const ListOptions(showHidden: true),
        );
        for (final child in children) {
          await _wipeFile(provider, child.path);
        }
      } else {
        final size = stat.size;
        if (size > 0) {
          if (provider is SecureEraseCapable) {
            final capable = provider as SecureEraseCapable;
            await capable.secureErase(path).drain();
          } else {
            await _zeroFill(provider, path, size);
          }
        }
      }
    } catch (e) {
      // Ignore wipe errors and fall back to normal delete
    }
  }

  /// Zero-fills a file through the provider's streaming write path.
  ///
  /// Fallback used by providers without in-place secure erase (mostly remote
  /// backends, where wiping re-uploads zero bytes). Paces production so the
  /// streaming consumer can drain, but yields control roughly once per
  /// megabyte instead of once per chunk.
  Future<void> _zeroFill(
    StorageProvider provider,
    String path,
    int size,
  ) async {
    final controller = StreamController<List<int>>();
    final stream = provider.write(path, controller.stream);
    final writeFuture = stream.drain();

    const chunkSize = 64 * 1024;
    var remaining = size;
    var chunkIndex = 0;
    try {
      while (remaining > 0) {
        final writeSize = remaining < chunkSize ? remaining : chunkSize;
        controller.add(List<int>.filled(writeSize, 0));
        remaining -= writeSize;
        chunkIndex++;
        if (chunkIndex % 16 == 0) {
          await Future<void>.delayed(Duration.zero);
        }
      }
    } finally {
      await controller.close();
    }
    await writeFuture;
  }

  /// Rename a single entry
  /// A write claim on [path] of [provider], for metadata jobs.
  ResourceClaim _writeClaim(
    StorageProvider provider,
    String path, {
    ResourceScope scope = ResourceScope.self,
  }) => ResourceClaim(
    resource: OperationResourceKey(
      providerId: _operationProviderId(provider),
      path: path,
      caseSensitive: !Platform.isWindows,
    ),
    access: ResourceAccess.write,
    scope: scope,
  );

  /// Renames [entry] as a lightweight rename job: it waits for work on the
  /// entry or its new name, but not for a free slot.
  Future<void> rename({
    required StorageProvider provider,
    required FileEntry entry,
    required String newName,
  }) {
    final newPath = provider.joinPath(provider.dirname(entry.path), newName);
    return _runAsJob(
      type: OperationType.rename,
      label: 'Yeniden adlandırma',
      progressOperation: TransferOperation.move,
      lightweight: true,
      source: entry.path,
      target: newPath,
      claims: [
        _writeClaim(
          provider,
          entry.path,
          scope: entry.isDirectory ? ResourceScope.subtree : ResourceScope.self,
        ),
        _writeClaim(provider, newPath),
      ],
      cancelledBeforeStart: () {},
      body: (_, _) =>
          _renameNow(provider: provider, entry: entry, newName: newName),
    );
  }

  Future<void> _renameNow({
    required StorageProvider provider,
    required FileEntry entry,
    required String newName,
  }) async {
    final progress = ref.read(operationProgressProvider.notifier);

    progress.setProgress(
      TransferProgress(
        operation: TransferOperation.move,
        state: TransferState.inProgress,
        currentFile: entry,
      ),
    );

    try {
      await provider.rename(entry.path, newName);
      progress.setProgress(
        TransferProgress(
          operation: TransferOperation.move,
          state: TransferState.completed,
          currentFile: entry,
        ),
      );
    } catch (e) {
      progress.setProgress(
        TransferProgress(
          operation: TransferOperation.move,
          state: TransferState.failed,
          error: e.toString(),
          currentFile: entry,
        ),
      );
      rethrow;
    }
  }

  /// Create a new directory, as a lightweight job.
  Future<void> mkdir({
    required StorageProvider provider,
    required String parentPath,
    required String name,
  }) {
    final newPath = provider.joinPath(parentPath, name);
    return _runAsJob(
      type: OperationType.createFolder,
      label: 'Klasör oluşturma',
      progressOperation: TransferOperation.write,
      lightweight: true,
      target: newPath,
      claims: [_writeClaim(provider, newPath, scope: ResourceScope.subtree)],
      cancelledBeforeStart: () {},
      body: (_, _) async {
        try {
          await provider.mkdir(newPath);
        } catch (error) {
          final recovery = PermissionRecoveryPolicy.recoveryRequest(
            provider: provider,
            error: error,
            operation: PermissionRecoveryOperation.mkdir,
            sourcePaths: [newPath],
          );
          ref
              .read(operationProgressProvider.notifier)
              .setProgress(
                TransferProgress(
                  operation: TransferOperation.write,
                  state: TransferState.failed,
                  error: error.toString(),
                  permissionRecovery: recovery,
                ),
              );
          rethrow;
        }
      },
    );
  }

  /// Create a new empty file, as a lightweight job. A write that reports
  /// failure is raised as a [StorageException].
  Future<void> createFile({
    required StorageProvider provider,
    required String parentPath,
    required String name,
  }) {
    final newPath = provider.joinPath(parentPath, name);
    return _runAsJob(
      type: OperationType.createFile,
      label: 'Dosya oluşturma',
      progressOperation: TransferOperation.write,
      lightweight: true,
      target: newPath,
      claims: [_writeClaim(provider, newPath)],
      cancelledBeforeStart: () {},
      body: (_, _) async {
        final result = await provider.write(newPath, const Stream.empty()).last;
        if (result.state == TransferState.failed ||
            result.state == TransferState.cancelled) {
          throw StorageException(
            result.error ?? 'Dosya oluşturulamadı.',
            path: newPath,
          );
        }
      },
    );
  }

  /// Cancel the current operation
  void cancelOperation() {
    for (final token in _activeTokens) {
      token.pauseToken?.resume();
      token.cancel();
    }
    for (final token in _activePauseTokens) {
      token.resume();
    }
    _activePauseTokens.clear();
    for (final id in _scheduledOperationIds) {
      _operationScheduler.cancel(id);
    }
    _scheduledOperationIds.clear();
    _activeTokens.clear();
  }

  /// Paste from clipboard to the given destination
  Future<void> paste({
    required StorageProvider destProvider,
    required String destPath,
  }) async {
    final verifyCopies = await _copyVerificationEnabled();
    final clipboard = ref.read(fileClipboardProvider);
    if (clipboard == null || clipboard.sourcePaths.isEmpty) return;
    final sourceProvider = ref
        .read(storageProviderRegistryProvider.notifier)
        .get(clipboard.sourceProviderId);
    if (sourceProvider == null) return;
    final sourceClaims = clipboard.sourcePaths
        .cast<String>()
        .map(
          (path) => ResourceClaim(
            resource: OperationResourceKey(
              providerId: _operationProviderId(sourceProvider),
              path: path,
              caseSensitive: !Platform.isWindows,
            ),
            access: clipboard.operation == ClipboardOperation.cut
                ? ResourceAccess.write
                : ResourceAccess.read,
            scope: ResourceScope.subtree,
          ),
        )
        .toList();
    sourceClaims.add(
      ResourceClaim(
        resource: OperationResourceKey(
          providerId: _operationProviderId(destProvider),
          path: destPath,
          caseSensitive: !Platform.isWindows,
        ),
        access: ResourceAccess.write,
        scope: ResourceScope.subtree,
      ),
    );
    final operationId = 'paste-${DateTime.now().microsecondsSinceEpoch}';
    _scheduledOperationIds.add(operationId);
    final transferOperation = clipboard.operation == ClipboardOperation.cut
        ? TransferOperation.move
        : TransferOperation.copy;
    _publishQueuedProgress(transferOperation, clipboard.sourcePaths.length);
    final handle = _operationScheduler.submit(
      OperationJob(
        id: operationId,
        type: clipboard.operation == ClipboardOperation.cut
            ? OperationType.move
            : OperationType.copy,
        label: clipboard.operation == ClipboardOperation.cut
            ? 'Taşıma'
            : 'Kopyalama',
        source: clipboard.sourcePaths.join('\n'),
        target: destPath,
        sourceProviderId: _operationProviderId(sourceProvider),
        targetProviderId: _operationProviderId(destProvider),
        claims: sourceClaims,
        run: (executionContext) async {
          final cancelToken = CancelToken(operationId: operationId);
          final watcher = Timer.periodic(const Duration(milliseconds: 100), (
            _,
          ) {
            if (executionContext.isCancelled) cancelToken.cancel();
          });
          try {
            await _pasteNow(
              destProvider: destProvider,
              destPath: destPath,
              operationCancelToken: cancelToken,
              verifyCopies: verifyCopies,
              onProgress: executionContext.reportProgress,
            );
            executionContext.throwIfCancelled();
          } finally {
            watcher.cancel();
          }
        },
      ),
    );
    final result = await handle.completion;
    _scheduledOperationIds.remove(operationId);
    if (result.state == OperationJobState.failed && result.error != null) {
      ref
          .read(operationProgressProvider.notifier)
          .setProgress(
            TransferProgress(
              operation: transferOperation,
              state: TransferState.failed,
              error: result.error,
            ),
          );
    } else if (result.state == OperationJobState.cancelled) {
      ref
          .read(operationProgressProvider.notifier)
          .setProgress(
            TransferProgress(
              operation: transferOperation,
              state: TransferState.cancelled,
            ),
          );
    }
  }

  Future<void> _pasteNow({
    required StorageProvider destProvider,
    required String destPath,
    CancelToken? operationCancelToken,
    required bool verifyCopies,
    OperationProgressReporter? onProgress,
  }) async {
    final clipboard = ref.read(fileClipboardProvider);
    if ((clipboard == null)) return;

    final registry = ref.read(storageProviderRegistryProvider.notifier);
    final sourceProvider = registry.get(clipboard.sourceProviderId);

    if (sourceProvider == null) return;

    final entries = <FileEntry>[];
    for (final path in clipboard.sourcePaths) {
      if (operationCancelToken?.isCancelled ?? false) return;
      try {
        entries.add(await sourceProvider.stat(path));
      } catch (error) {
        if (clipboard.operation == ClipboardOperation.cut) {
          ref
              .read(operationProgressProvider.notifier)
              .setProgress(
                TransferProgress(
                  operation: TransferOperation.move,
                  state: TransferState.failed,
                  error: 'Move preflight failed: $error',
                ),
              );
          return;
        }
      }
    }

    if (clipboard.operation == ClipboardOperation.copy) {
      await _copyNow(
        sourceProvider: sourceProvider,
        entries: entries,
        destProvider: destProvider,
        destPath: destPath,
        operationCancelToken: operationCancelToken,
        verifyCopies: verifyCopies,
        onProgress: onProgress,
      );
    } else {
      await _moveNow(
        sourceProvider: sourceProvider,
        entries: entries,
        destProvider: destProvider,
        destPath: destPath,
        operationCancelToken: operationCancelToken,
        verifyCopies: verifyCopies,
        onProgress: onProgress,
      );
    }
    if (clipboard.operation == ClipboardOperation.copy ||
        ref.read(operationProgressProvider)?.state == TransferState.completed) {
      ref.read(fileClipboardProvider.notifier).clear();
    }
  }

  Future<List<SyncItem>> analyzeSync({
    required StorageProvider sourceProvider,
    required String sourcePath,
    required StorageProvider destProvider,
    required String destPath,
    bool publishCompletion = true,
    CancelToken? operationCancelToken,
  }) async {
    final cancelToken = operationCancelToken ?? CancelToken();
    _activeTokens.add(cancelToken);
    final progress = ref.read(operationProgressProvider.notifier);

    if (_sameProvider(sourceProvider, destProvider) &&
        (_isSameOrDescendantPath(
              provider: sourceProvider,
              ancestor: sourcePath,
              candidate: destPath,
            ) ||
            _isSameOrDescendantPath(
              provider: sourceProvider,
              ancestor: destPath,
              candidate: sourcePath,
            ))) {
      throw StateError(
        'Senkronizasyon kaynak ve hedef klasörleri çakışamaz: '
        '$sourcePath <-> $destPath',
      );
    }

    progress.setProgress(
      TransferProgress(
        operation: TransferOperation.sync,
        state: TransferState.inProgress,
        isPreparing: true,
        currentFile: FileEntry(
          name: 'Scanning...',
          path: '',
          isDirectory: true,
          size: 0,
        ),
      ),
    );

    try {
      final syncItems = <SyncItem>[];
      final inventory = await _inventoryService.scan(
        sourceProvider,
        sourcePath,
        options: const FileTreeInventoryOptions(
          followSymbolicLinks: false,
          maxEntries: 100000,
          maxDepth: 128,
        ),
        cancelToken: cancelToken,
        onProgress: (inventoryProgress) {
          progress.setProgress(
            TransferProgress(
              operation: TransferOperation.sync,
              state: TransferState.inProgress,
              isPreparing: true,
              currentFile: FileEntry(
                name:
                    'Senkronizasyon taranıyor: ${inventoryProgress.currentPath}',
                path: inventoryProgress.currentPath,
                isDirectory: true,
              ),
              filesTransferred: inventoryProgress.filesDiscovered,
              totalFiles: inventoryProgress.entriesDiscovered,
              overallBytesTransferred: inventoryProgress.bytesDiscovered,
              overallTotalBytes: inventoryProgress.bytesDiscovered,
            ),
          );
        },
      );
      if (!inventory.isComplete) {
        throw StateError(
          'Synchronization inventory is incomplete: '
          '${inventory.issues.map((issue) => issue.message).join('; ')}',
        );
      }
      // An empty directory is logical content, not merely structure: it is
      // preserved as a sync item. Any directory with a descendant is created
      // structurally while preparing that descendant's parent paths.
      //
      // Collected in one pass: `any` over every item for every directory was
      // quadratic and dominated the scan of a 19k-file tree.
      final nonEmptyDirectoryPrefixes = <String>{};
      for (final item in inventory.items) {
        var slash = item.relativePath.indexOf('/');
        while (slash > 0) {
          nonEmptyDirectoryPrefixes.add(item.relativePath.substring(0, slash));
          slash = item.relativePath.indexOf('/', slash + 1);
        }
      }
      final emptyDirectories = inventory.items
          .where((item) => item.type == FileTreeEntryType.directory)
          .where(
            (directory) =>
                !nonEmptyDirectoryPrefixes.contains(directory.relativePath),
          )
          .toSet();
      final syncCandidates = inventory.items.where(
        (item) =>
            item.type != FileTreeEntryType.directory ||
            emptyDirectories.contains(item),
      );
      for (final manifestItem in syncCandidates) {
        if (cancelToken.isCancelled) break;
        final entry = _inventoryItemToEntry(manifestItem);
        final cleanRelative = manifestItem.relativePath;
        if (manifestItem.type == FileTreeEntryType.symbolicLink) {
          syncItems.add(
            SyncItem(
              sourceEntry: entry,
              relativePath: cleanRelative,
              depth: cleanRelative.split('/').length - 1,
              status: SyncStatus.inaccessible,
              isSelected: false,
              comparisonReason: 'symbolicLinkPolicyPending',
              error:
                  'Sembolik bağlantı bulundu; bağlantı aktarım politikası '
                  'uygulanmadan sessizce atlanamaz.',
            ),
          );
          continue;
        }
        // The destination probe is deferred: every candidate needs one `stat`
        // on the destination, and doing them one round trip at a time is what
        // made a 19k-file comparison take minutes.
        syncItems.add(
          SyncItem(
            sourceEntry: entry,
            relativePath: cleanRelative,
            depth: cleanRelative.split('/').length - 1,
            status: SyncStatus.missing,
            isSelected: true,
          ),
        );
      }

      // Probe the destination for every candidate at once. Results are written
      // back by index, so the comparison keeps the source order.
      //
      // This only *reads* the destination: no leaf is written, so the serial
      // guarantee of stateful protocols (AGENTS.md §2.4) is not at stake, and a
      // provider without [ParallelTransferCapable] still gets bounded
      // parallelism instead of one round trip per file. Writes in `executeSync`
      // stay exactly as serial as before.
      const probeConcurrency = _probeOnlyConcurrency;
      await runWithConcurrency(
        List<int>.generate(syncItems.length, (index) => index),
        probeConcurrency,
        (index) async {
          if (cancelToken.isCancelled) return;
          final item = syncItems[index];
          // Symbolic links stay unselected and unprobed: the link policy is
          // applied before anything is compared.
          if (item.status == SyncStatus.inaccessible &&
              item.comparisonReason == 'symbolicLinkPolicyPending') {
            return;
          }
          syncItems[index] = await _compareSyncItem(
            destProvider: destProvider,
            destPath: destPath,
            item: item,
          );
        },
      );

      if (cancelToken.isCancelled) {
        progress.setProgress(
          TransferProgress(
            operation: TransferOperation.sync,
            state: TransferState.cancelled,
          ),
        );
        _activeTokens.remove(cancelToken);
        return [];
      }

      progress.setProgress(
        TransferProgress(
          operation: TransferOperation.sync,
          state: publishCompletion
              ? TransferState.completed
              : TransferState.inProgress,
        ),
      );

      // Sort by relative path alphabetically
      syncItems.sort((a, b) => a.relativePath.compareTo(b.relativePath));

      return syncItems;
    } catch (e) {
      progress.setProgress(
        TransferProgress(
          operation: TransferOperation.sync,
          state: TransferState.failed,
          error: e.toString(),
        ),
      );
      rethrow;
    } finally {
      _activeTokens.remove(cancelToken);
    }
  }

  /// Compares one candidate against its destination entry.
  ///
  /// A destination `stat` answering `notFound` is the normal "this file is new"
  /// case; every other error makes the item unavailable rather than silently
  /// treating it as missing (AGENTS.md §4).
  Future<SyncItem> _compareSyncItem({
    required StorageProvider destProvider,
    required String destPath,
    required SyncItem item,
  }) async {
    final destEntryPath = destProvider.joinPath(destPath, item.relativePath);
    try {
      final destinationEntry = await destProvider.stat(destEntryPath);
      final source = item.sourceEntry;
      final timestampsDiffer =
          (source.modified == null) != (destinationEntry.modified == null) ||
          (source.modified != null &&
              destinationEntry.modified != null &&
              source.modified!.difference(destinationEntry.modified!).abs() >
                  const Duration(seconds: 2));
      final sizesDiffer = source.size != destinationEntry.size;
      final status = sizesDiffer || timestampsDiffer
          ? SyncStatus.modified
          : SyncStatus.identical;
      return SyncItem(
        sourceEntry: source,
        destinationEntry: destinationEntry,
        relativePath: item.relativePath,
        depth: item.depth,
        status: status,
        isSelected:
            status != SyncStatus.identical && status != SyncStatus.inaccessible,
        comparisonReason: switch ((sizesDiffer, timestampsDiffer)) {
          (true, true) => 'sizeAndModified',
          (true, false) => 'size',
          (false, true) => 'modified',
          (false, false) => null,
        },
      );
    } on StorageException catch (exception) {
      if (exception.code == StorageException.notFound) {
        return SyncItem(
          sourceEntry: item.sourceEntry,
          relativePath: item.relativePath,
          depth: item.depth,
          status: SyncStatus.missing,
          isSelected: true,
        );
      }
      return SyncItem(
        sourceEntry: item.sourceEntry,
        relativePath: item.relativePath,
        depth: item.depth,
        status: SyncStatus.inaccessible,
        isSelected: false,
        comparisonReason: 'destinationUnreadable',
        error: exception.message,
      );
    } catch (exception) {
      return SyncItem(
        sourceEntry: item.sourceEntry,
        relativePath: item.relativePath,
        depth: item.depth,
        status: SyncStatus.inaccessible,
        isSelected: false,
        comparisonReason: 'destinationUnreadable',
        error: exception.toString().split('\n').first,
      );
    }
  }

  /// Runs a synchronization as one job of the single [OperationScheduler]
  /// (AGENTS.md §3A): it takes resource locks, waits for conflicting work,
  /// appears in [operationSnapshot] and is cancelled through the same gateway
  /// as copy/move/delete. A sync with failed files ends as `failed`.
  Future<SyncExecutionResult> executeSync({
    required StorageProvider sourceProvider,
    required StorageProvider destProvider,
    required String destPath,
    required List<SyncItem> selectedItems,
    bool publishCompletion = true,
    CancelToken? operationCancelToken,
  }) async {
    final caseSensitive = !Platform.isWindows;
    final claims = <ResourceClaim>[
      ...selectedItems.map(
        (item) => ResourceClaim(
          resource: OperationResourceKey(
            providerId: _operationProviderId(sourceProvider),
            path: item.sourceEntry.path,
            caseSensitive: caseSensitive,
          ),
          access: ResourceAccess.read,
          scope: item.sourceEntry.isDirectory
              ? ResourceScope.subtree
              : ResourceScope.self,
        ),
      ),
      ResourceClaim(
        resource: OperationResourceKey(
          providerId: _operationProviderId(destProvider),
          path: destPath,
          caseSensitive: caseSensitive,
        ),
        access: ResourceAccess.write,
        scope: ResourceScope.subtree,
      ),
    ];
    final operationId = 'sync-${DateTime.now().microsecondsSinceEpoch}';
    _scheduledOperationIds.add(operationId);
    _publishQueuedProgress(TransferOperation.sync, selectedItems.length);
    SyncExecutionResult? result;
    final handle = _operationScheduler.submit(
      OperationJob(
        id: operationId,
        type: OperationType.synchronize,
        label: 'Senkronizasyon',
        source: selectedItems.map((item) => item.sourceEntry.path).join('\n'),
        target: destPath,
        sourceProviderId: _operationProviderId(sourceProvider),
        targetProviderId: _operationProviderId(destProvider),
        claims: claims,
        run: (executionContext) async {
          final token = operationCancelToken ?? CancelToken();
          token.operationId ??= operationId;
          final watcher = Timer.periodic(const Duration(milliseconds: 100), (
            _,
          ) {
            if (executionContext.isCancelled) token.cancel();
          });
          try {
            final finished = await _executeSyncNow(
              sourceProvider: sourceProvider,
              destProvider: destProvider,
              destPath: destPath,
              selectedItems: selectedItems,
              publishCompletion: publishCompletion,
              operationCancelToken: token,
            );
            result = finished;
            if (!finished.cancelled && finished.failedFiles > 0) {
              // The scheduler must record `failed`, not `completed`; the
              // detailed result is still returned to the caller below.
              throw StateError(
                finished.failures.isEmpty
                    ? 'Sync failed for ${finished.failedFiles} file(s).'
                    : finished.failures.first.message,
              );
            }
          } finally {
            watcher.cancel();
          }
        },
      ),
    );
    final snapshot = await handle.completion;
    _scheduledOperationIds.remove(operationId);
    if (result != null) return result!;
    final cancelled = snapshot.state == OperationJobState.cancelled;
    return SyncExecutionResult(
      createdFiles: 0,
      updatedFiles: 0,
      failedFiles: cancelled ? 0 : selectedItems.length,
      cancelled: cancelled,
      failures: [
        if (!cancelled)
          SyncFileFailure(
            relativePath: '<operation>',
            message: (snapshot.error ?? 'Sync failed').split('\n').first,
          ),
      ],
    );
  }

  /// Provider id of the local file system in resource claims. Archive and
  /// chunk work runs on local paths only (dart:io).
  static const String _localProviderId = 'local';

  ResourceClaim _localClaim(
    String path, {
    required ResourceAccess access,
    required ResourceScope scope,
  }) => ResourceClaim(
    resource: OperationResourceKey(
      providerId: _localProviderId,
      path: path,
      caseSensitive: !Platform.isWindows,
    ),
    access: access,
    scope: scope,
  );

  /// Runs [body] as one job of the single [OperationScheduler]
  /// (AGENTS.md §3A). The job gets its own [CancelToken]: single cancel,
  /// cancel all and pause reach it through the same gateway as copy. An error
  /// from [body] is rethrown to the caller unchanged; a job cancelled before
  /// it started returns [cancelledBeforeStart] (which may throw instead).
  Future<T> _runAsJob<T>({
    required OperationType type,
    required String label,
    required TransferOperation progressOperation,
    required List<ResourceClaim> claims,
    required Future<T> Function(
      CancelToken token,
      OperationExecutionContext context,
    )
    body,
    required T Function() cancelledBeforeStart,
    String? source,
    String? target,
    String? sourceProviderId,
    String? targetProviderId,
    int totalFiles = 1,
    bool lightweight = false,
  }) async {
    final operationId = '${type.name}-${DateTime.now().microsecondsSinceEpoch}';
    _scheduledOperationIds.add(operationId);
    // A lightweight job is near-instant; announcing it as queued would
    // replace the progress of a transfer that is running meanwhile.
    if (!lightweight) _publishQueuedProgress(progressOperation, totalFiles);
    late T result;
    var finished = false;
    Object? failure;
    StackTrace? failureStack;
    final handle = _operationScheduler.submit(
      OperationJob(
        id: operationId,
        type: type,
        label: label,
        source: source,
        target: target,
        sourceProviderId: sourceProviderId,
        targetProviderId: targetProviderId,
        claims: claims,
        lightweight: lightweight,
        run: (executionContext) async {
          final token = CancelToken()
            ..operationId = operationId
            ..pauseToken = PauseToken();
          _activeTokens.add(token);
          final watcher = Timer.periodic(const Duration(milliseconds: 100), (
            _,
          ) {
            if (executionContext.isCancelled) token.cancel();
          });
          try {
            result = await body(token, executionContext);
            finished = true;
          } catch (error, stack) {
            failure = error;
            failureStack = stack;
            rethrow;
          } finally {
            watcher.cancel();
            _activeTokens.remove(token);
          }
        },
      ),
    );
    await handle.completion;
    _scheduledOperationIds.remove(operationId);
    final error = failure;
    if (error != null) Error.throwWithStackTrace(error, failureStack!);
    if (finished) return result;
    return cancelledBeforeStart();
  }

  /// Copies or moves [entries] to every destination panel as ONE job
  /// (AGENTS.md §3A). The sources stay locked from the first target to the
  /// source deletion. Each target is copied by [_copyNow]; a move deletes
  /// its sources once, after every target succeeded, through
  /// [_deleteMovedSources] like a single-panel move. A panel whose
  /// connection is unavailable (null provider) fails that target.
  Future<MultiPanelTransferResult> transferToPanels({
    required TransferOperation operation,
    required StorageProvider sourceProvider,
    required List<FileEntry> entries,
    required List<PanelId> destinationPanelIds,
    required Map<PanelId, StorageProvider?> destinationProviders,
    required Map<PanelId, String> destinationPaths,
    Future<String?> Function(String fileName)? overwriteCallback,
  }) {
    assert(
      operation == TransferOperation.copy ||
          operation == TransferOperation.move,
    );
    final isMove = operation == TransferOperation.move;
    return _runAsJob(
      type: isMove ? OperationType.move : OperationType.copy,
      label: isMove ? 'Taşıma' : 'Kopyalama',
      progressOperation: operation,
      totalFiles: entries.length,
      source: entries.map((entry) => entry.path).join('\n'),
      target: destinationPaths.values.join('\n'),
      sourceProviderId: _operationProviderId(sourceProvider),
      // One end for the route: the target connection when every panel
      // writes to the same one, none when they differ.
      targetProviderId: {
        for (final destination in destinationProviders.values.nonNulls)
          _operationProviderId(destination),
      }.singleOrNull,
      claims: [
        for (final entry in entries)
          ResourceClaim(
            resource: OperationResourceKey(
              providerId: _operationProviderId(sourceProvider),
              path: entry.path,
              caseSensitive: !Platform.isWindows,
            ),
            access: isMove ? ResourceAccess.write : ResourceAccess.read,
            scope: entry.isDirectory
                ? ResourceScope.subtree
                : ResourceScope.self,
          ),
        for (final panelId in destinationPanelIds)
          if (destinationProviders[panelId] case final destination?)
            ResourceClaim(
              resource: OperationResourceKey(
                providerId: _operationProviderId(destination),
                path: destinationPaths[panelId]!,
                caseSensitive: !Platform.isWindows,
              ),
              access: ResourceAccess.write,
              scope: ResourceScope.subtree,
            ),
      ],
      cancelledBeforeStart: () => MultiPanelTransferResult(
        operation: operation,
        targets: [
          for (final panelId in destinationPanelIds)
            PanelTransferTargetResult(
              panelId: panelId,
              state: PanelTransferTargetState.cancelled,
            ),
        ],
        sourceDeleted: false,
      ),
      body: (token, context) async {
        final verifyCopies = await _copyVerificationEnabled();
        return const MultiPanelTransferCoordinator().execute(
          operation: operation,
          targetPanelIds: destinationPanelIds,
          transferTarget: (panelId) {
            final destination = destinationProviders[panelId];
            if (destination == null) {
              throw StateError('Destination panel connection is unavailable.');
            }
            return _copyNow(
              sourceProvider: sourceProvider,
              entries: entries,
              destProvider: destination,
              destPath: destinationPaths[panelId]!,
              isMove: isMove,
              publishCompletion: false,
              overwriteCallback: overwriteCallback,
              operationCancelToken: token,
              verifyCopies: verifyCopies,
              onProgress: context.reportProgress,
            );
          },
          deleteSource: isMove
              ? () async {
                  final deletion = await _deleteMovedSources(
                    sourceProvider: sourceProvider,
                    entries: entries,
                    cancelToken: token,
                  );
                  if (deletion != null) {
                    throw _MoveSourceKept(deletion.message);
                  }
                }
              : null,
          publishFinalProgress: ref
              .read(operationProgressProvider.notifier)
              .setProgress,
        );
      },
    );
  }

  /// Compresses [entries] once and places the archive in every destination
  /// panel (the first target is compressed, the others receive a verified
  /// copy), as one compress job.
  Future<MultiPanelTransferResult> compressToPanels({
    required List<FileEntry> entries,
    required StorageProvider sourceProvider,
    required List<PanelId> destinationPanelIds,
    required Map<PanelId, String> destinationPaths,
    required String archiveName,
    required ArchiveFormat format,
    String? password,
    ArchiveExclusion? exclusion,
  }) {
    return _runAsJob(
      type: OperationType.compress,
      label: 'Arşivleme',
      progressOperation: TransferOperation.zip,
      totalFiles: entries.length,
      source: entries.map((entry) => entry.path).join('\n'),
      target: destinationPaths.values.join('\n'),
      claims: [
        for (final entry in entries)
          _localClaim(
            entry.path,
            access: ResourceAccess.read,
            scope: entry.isDirectory
                ? ResourceScope.subtree
                : ResourceScope.self,
          ),
        for (final path in destinationPaths.values.toSet())
          _localClaim(
            path,
            access: ResourceAccess.write,
            scope: ResourceScope.subtree,
          ),
      ],
      cancelledBeforeStart: () => MultiPanelTransferResult(
        operation: TransferOperation.zip,
        targets: [
          for (final panelId in destinationPanelIds)
            PanelTransferTargetResult(
              panelId: panelId,
              state: PanelTransferTargetState.cancelled,
            ),
        ],
        sourceDeleted: false,
      ),
      body: (token, _) => _compressToPanelsNow(
        entries: entries,
        sourceProvider: sourceProvider,
        destinationPanelIds: destinationPanelIds,
        destinationPaths: destinationPaths,
        archiveName: archiveName,
        format: format,
        password: password,
        cancelToken: token,
        exclusion: exclusion,
      ),
    );
  }

  Future<MultiPanelTransferResult> _compressToPanelsNow({
    required List<FileEntry> entries,
    required StorageProvider sourceProvider,
    required List<PanelId> destinationPanelIds,
    required Map<PanelId, String> destinationPaths,
    required String archiveName,
    required ArchiveFormat format,
    required CancelToken cancelToken,
    String? password,
    ArchiveExclusion? exclusion,
  }) async {
    final archiveService = ref.read(archiveServiceProvider.notifier);
    final progressNotifier = ref.read(operationProgressProvider.notifier);
    // Manifest creation walks the complete selection, including hidden files.
    // Publish this phase before starting it so the UI never appears idle after
    // the archive-name dialog closes.
    progressNotifier.setProgress(
      TransferProgress(
        operation: TransferOperation.zip,
        state: TransferState.inProgress,
        isPreparing: true,
        currentFile: FileEntry(
          name: 'Arşiv içeriği hazırlanıyor…',
          path: '',
          isDirectory: true,
          modified: DateTime.now(),
        ),
        totalFiles: entries.length,
      ),
    );
    final manifest = await archiveService.createManifest(
      entries: entries,
      sourceProvider: sourceProvider,
      cancelToken: cancelToken,
      exclusion: exclusion,
      onProgress: (inventoryProgress) {
        progressNotifier.setProgress(
          TransferProgress(
            operation: TransferOperation.zip,
            state: TransferState.inProgress,
            isPreparing: true,
            currentFile: FileEntry(
              name:
                  'Arşiv içeriği hazırlanıyor: ${inventoryProgress.currentPath}',
              path: inventoryProgress.currentPath,
              isDirectory: true,
            ),
            filesTransferred: inventoryProgress.filesDiscovered,
            totalFiles: inventoryProgress.entriesDiscovered,
            overallBytesTransferred: inventoryProgress.bytesDiscovered,
            overallTotalBytes: inventoryProgress.bytesDiscovered,
          ),
        );
      },
    );
    progressNotifier.setProgress(
      TransferProgress(
        operation: TransferOperation.zip,
        state: TransferState.inProgress,
        currentFile: FileEntry(
          name: 'Disk alanı kontrol ediliyor…',
          path: '',
          isDirectory: true,
          modified: DateTime.now(),
        ),
        totalFiles: manifest.totalFiles,
        totalBytes: manifest.totalBytes,
      ),
    );
    await archiveService.checkManifestAvailableSpace(
      manifest: manifest,
      destinationDirectories: destinationPaths.values,
      format: format,
    );

    var firstTargetAttempted = false;
    String? sourceArchivePath;

    return const MultiPanelTransferCoordinator().execute(
      operation: TransferOperation.zip,
      targetPanelIds: destinationPanelIds,
      transferTarget: (panelId) async {
        final destinationDirectory = destinationPaths[panelId]!;
        final isFirstTarget = !firstTargetAttempted;
        firstTargetAttempted = true;
        TransferProgress? finalProgress;

        if (isFirstTarget) {
          await for (final progress in archiveService.compressManifest(
            manifest: manifest,
            destDir: destinationDirectory,
            archiveName: archiveName,
            format: format,
            password: password,
            cancelToken: cancelToken,
          )) {
            if (progress.isFinished) {
              finalProgress = progress;
            } else {
              progressNotifier.setProgress(progress);
            }
          }
          if (finalProgress?.state == TransferState.completed) {
            sourceArchivePath = archiveService.archivePath(
              destinationDirectory: destinationDirectory,
              archiveName: archiveName,
              format: format,
            );
          }
        } else if (sourceArchivePath != null) {
          await for (final progress in archiveService.copyArchiveTo(
            manifest: manifest,
            sourceArchivePath: sourceArchivePath!,
            destDir: destinationDirectory,
            archiveName: archiveName,
            format: format,
            cancelToken: cancelToken,
          )) {
            if (progress.isFinished) {
              finalProgress = progress;
            } else {
              progressNotifier.setProgress(progress);
            }
          }
        } else {
          finalProgress = TransferProgress(
            operation: TransferOperation.zip,
            state: TransferState.failed,
            error:
                'İlk hedef arşivi oluşturamadı; diğer hedeflere kopyalama yapılmadı.',
          );
        }

        return finalProgress ??
            TransferProgress(
              operation: TransferOperation.zip,
              state: TransferState.failed,
              error: 'Arşiv işlemi nihai sonuç üretmeden tamamlandı.',
            );
      },
      publishFinalProgress: progressNotifier.setProgress,
    );
  }

  /// Extracts [archivePath] into [destDir] as one extract job. Every update
  /// is published to the operation progress and passed to [onProgress].
  /// Returns the last update; an extraction error is rethrown.
  Future<TransferProgress> extractArchive({
    required String archivePath,
    required String destDir,
    String? password,
    void Function(TransferProgress progress)? onProgress,
  }) {
    TransferProgress cancelled() => TransferProgress(
      operation: TransferOperation.unzip,
      state: TransferState.cancelled,
    );
    return _runAsJob(
      type: OperationType.extract,
      label: 'Arşivden çıkarma',
      progressOperation: TransferOperation.unzip,
      source: archivePath,
      target: destDir,
      claims: [
        _localClaim(
          archivePath,
          access: ResourceAccess.read,
          scope: ResourceScope.self,
        ),
        _localClaim(
          destDir,
          access: ResourceAccess.write,
          scope: ResourceScope.subtree,
        ),
      ],
      cancelledBeforeStart: cancelled,
      body: (token, _) async {
        final progressNotifier = ref.read(operationProgressProvider.notifier);
        TransferProgress? last;
        await for (final progress
            in ref
                .read(archiveServiceProvider.notifier)
                .extract(
                  archivePath: archivePath,
                  destDir: destDir,
                  password: password,
                  cancelToken: token,
                )) {
          last = progress;
          progressNotifier.setProgress(progress);
          onProgress?.call(progress);
        }
        if (token.isCancelled) return last ?? cancelled();
        return last ??
            TransferProgress(
              operation: TransferOperation.unzip,
              state: TransferState.completed,
            );
      },
    );
  }

  /// Splits [entry] into numbered parts next to it, as one split job.
  /// Returns the part count; cancellation throws [FileChunkCancelled].
  Future<int> splitFile({
    required FileEntry entry,
    required int partSizeBytes,
  }) {
    return _runAsJob(
      type: OperationType.split,
      label: 'Parçalara ayırma',
      progressOperation: TransferOperation.write,
      source: entry.path,
      target: p.dirname(entry.path),
      claims: [
        _localClaim(
          entry.path,
          access: ResourceAccess.read,
          scope: ResourceScope.self,
        ),
        _localClaim(
          p.dirname(entry.path),
          access: ResourceAccess.write,
          scope: ResourceScope.subtree,
        ),
      ],
      cancelledBeforeStart: () => throw const FileChunkCancelled(),
      body: (token, _) => const FileChunkService().split(
        entry: entry,
        partSizeBytes: partSizeBytes,
        onProgress: ref.read(operationProgressProvider.notifier).setProgress,
        cancelToken: token,
      ),
    );
  }

  /// Joins a part family back into one file next to it, as one merge job.
  /// Returns the output path; cancellation throws [FileChunkCancelled].
  Future<String> mergeFileParts({required List<FileEntry> entries}) {
    final folder = p.dirname(entries.first.path);
    return _runAsJob(
      type: OperationType.merge,
      label: 'Parçaları birleştirme',
      progressOperation: TransferOperation.write,
      totalFiles: entries.length,
      source: entries.map((entry) => entry.path).join('\n'),
      target: folder,
      claims: [
        for (final entry in entries)
          _localClaim(
            entry.path,
            access: ResourceAccess.read,
            scope: ResourceScope.self,
          ),
        _localClaim(
          folder,
          access: ResourceAccess.write,
          scope: ResourceScope.subtree,
        ),
      ],
      cancelledBeforeStart: () => throw const FileChunkCancelled(),
      body: (token, _) => const FileChunkService().merge(
        entries: entries,
        onProgress: ref.read(operationProgressProvider.notifier).setProgress,
        cancelToken: token,
      ),
    );
  }

  Future<SyncExecutionResult> _executeSyncNow({
    required StorageProvider sourceProvider,
    required StorageProvider destProvider,
    required String destPath,
    required List<SyncItem> selectedItems,
    required bool publishCompletion,
    required CancelToken operationCancelToken,
  }) async {
    final verifyCopies = await _copyVerificationEnabled();
    destProvider = await _destinationProviderForTransfer(destProvider);
    final cancelToken = operationCancelToken;
    // A sync can wait while paused. Without a pause token registered here,
    // `cancelOperation` had nothing to resume, so the cancel was only noticed
    // after that paused wait returned - which read as "cancel does nothing".
    final pauseToken = cancelToken.pauseToken ?? PauseToken();
    cancelToken.pauseToken = pauseToken;
    _activeTokens.add(cancelToken);
    _activePauseTokens.add(pauseToken);
    final progress = ref.read(operationProgressProvider.notifier);
    final overallTotalBytes = selectedItems.fold<int>(
      0,
      (sum, item) => sum + item.sourceEntry.size,
    );
    final rateTracker = TransferRateTracker();
    rateTracker.addSample(0);
    var overallBytesTransferred = 0;
    var filesTransferred = 0;
    var speed = 0.0;
    var operationFailed = false;
    var createdFiles = 0;
    var updatedFiles = 0;
    var failedFiles = 0;
    final failures = <SyncFileFailure>[];
    // Non-fatal notes from the shared target transaction (e.g. a backup that
    // could not be removed after a verified write).
    final warnings = <String>[];
    FileEntry? currentFile;
    var currentBytes = 0;
    var currentTotal = 0;
    PermissionRecoveryRequest? permissionRecovery;

    progress.setProgress(
      TransferProgress(
        operation: TransferOperation.sync,
        state: TransferState.inProgress,
        overallTotalBytes: overallTotalBytes,
        totalFiles: selectedItems.length,
      ),
    );

    try {
      // Folders are prepared per item, just before that item needs them, so the
      // first file is written as soon as the preview is confirmed instead of
      // after every folder of the tree has been created (which read as "it is
      // still calculating" for a large sync). The set keeps each directory to
      // one existence probe and one creation.
      final preparedDirectories = <String>{destPath};
      Future<void> prepareDirectoriesFor(SyncItem item) async {
        final segments = item.relativePath
            .replaceAll('\\', '/')
            .split('/')
            .where((segment) => segment.isNotEmpty)
            .toList();
        for (var index = 0; index < segments.length - 1; index++) {
          final directory = destProvider.joinPath(
            destPath,
            segments.take(index + 1).join('/'),
          );
          if (!preparedDirectories.add(directory)) continue;
          if (await destProvider.exists(directory)) continue;
          await destProvider.mkdir(directory);
        }
      }

      // Leaves are independent files, so they run in parallel up to the limit
      // both endpoints allow. A stateful protocol (FTP/SMB) reports 1 and keeps
      // the proven serial path; Local and the parallel-capable providers share
      // the pool (AGENTS.md §2.4, §7). Every shared counter below is updated
      // without an intervening await, so the single-threaded event loop needs
      // no lock.
      final leafItems = <SyncItem>[];
      for (final item in selectedItems) {
        if (!item.sourceEntry.isDirectory) leafItems.add(item);
      }
      final leafConcurrency = _leafTransferConcurrency(
        sourceProvider,
        destProvider,
      );

      Future<void> transferLeaf(SyncItem item) async {
        if (cancelToken.isCancelled) return;
        await prepareDirectoriesFor(item);

        currentFile = item.sourceEntry;
        currentBytes = 0;
        currentTotal = item.sourceEntry.size;
        var lastPublishedBytes = 0;
        // Bytes this leaf has already added to the running overall total, so a
        // provider that re-reports a leaf's progress never double counts it.
        var lastReportedBytesForLeaf = 0;
        var itemFailed = false;
        final destEntryPath = destProvider.joinPath(
          destPath,
          item.relativePath,
        );

        progress.setProgress(
          TransferProgress(
            operation: TransferOperation.sync,
            state: TransferState.inProgress,
            currentFile: currentFile,
            totalBytes: currentTotal,
            overallBytesTransferred: overallBytesTransferred,
            overallTotalBytes: overallTotalBytes,
            filesTransferred: filesTransferred,
            totalFiles: selectedItems.length,
            speed: speed,
          ),
        );

        _TargetTransaction? targetTransaction;
        try {
          await _guardTransferTarget(
            sourceProvider: sourceProvider,
            destProvider: destProvider,
            source: item.sourceEntry,
            targetPath: destEntryPath,
          );
          targetTransaction = await _beginTargetTransaction(
            provider: destProvider,
            targetPath: destEntryPath,
            targetExists: await destProvider.exists(destEntryPath),
          );
          final preparedVerifications = verifyCopies
              ? await _verificationService.prepareSources([
                  FileVerificationExpectation(
                    sourceProvider: sourceProvider,
                    sourcePath: item.sourceEntry.path,
                    targetProvider: destProvider,
                    targetPath: destEntryPath,
                    expectedSize: item.sourceEntry.size,
                    expectedSymlink: item.sourceEntry.symlink,
                    expectedSymlinkTarget: item.sourceEntry.symlinkTarget,
                  ),
                ], cancelToken: cancelToken)
              : null;
          final stream = _transferLeaf(
            sourceProvider: sourceProvider,
            destProvider: destProvider,
            source: item.sourceEntry,
            targetPath: destEntryPath,
            cancelToken: cancelToken,
            // The backup moved any old target away; overwrite only covers a
            // file that appeared in between.
            options: const CopyOptions(overwrite: true),
            preserveModified: true,
          );

          await for (final providerProgress in stream) {
            currentTotal = providerProgress.totalBytes > 0
                ? providerProgress.totalBytes
                : item.sourceEntry.size;
            currentBytes = providerProgress.bytesTransferred;
            if (currentTotal > 0 && currentBytes > currentTotal) {
              currentBytes = currentTotal;
            }
            // Several leaves can be in flight, so the overall figure is a
            // running total rather than one file's offset from a snapshot.
            overallBytesTransferred +=
                currentBytes - (lastReportedBytesForLeaf ?? 0);
            lastReportedBytesForLeaf = currentBytes;
            if (overallBytesTransferred > overallTotalBytes &&
                overallTotalBytes > 0) {
              overallBytesTransferred = overallTotalBytes;
            }
            speed = rateTracker.addSample(
              overallBytesTransferred,
              timestamp: providerProgress.timestamp,
            );
            final progressInterval = currentTotal > 0
                ? (currentTotal ~/ 100).clamp(1024 * 1024, 50 * 1024 * 1024)
                : 1024 * 1024;
            final shouldPublish =
                providerProgress.state != TransferState.inProgress ||
                currentBytes == 0 ||
                currentBytes >= currentTotal ||
                currentBytes - lastPublishedBytes >= progressInterval;
            if (shouldPublish) {
              lastPublishedBytes = currentBytes;
              progress.setProgress(
                TransferProgress(
                  operation: TransferOperation.sync,
                  state: providerProgress.state == TransferState.cancelled
                      ? TransferState.cancelled
                      : TransferState.inProgress,
                  currentFile: currentFile,
                  filesTransferred: filesTransferred,
                  totalFiles: selectedItems.length,
                  bytesTransferred: currentBytes,
                  totalBytes: currentTotal,
                  overallBytesTransferred: overallBytesTransferred,
                  overallTotalBytes: overallTotalBytes,
                  speed: speed,
                  error: providerProgress.error,
                ),
              );
            }
            if (providerProgress.state == TransferState.failed && !itemFailed) {
              if (providerProgress.error != null) {
                await _recordRemoteSizeLimitFailure(
                  destProvider,
                  providerProgress.error!,
                );
              }
              operationFailed = true;
              itemFailed = true;
              failedFiles++;
              failures.add(
                SyncFileFailure(
                  relativePath: item.relativePath,
                  message: providerProgress.error ?? 'Transfer failed',
                ),
              );
              final code = providerProgress.errorCode;
              if (code == 1 || code == 5 || code == 13) {
                throw StorageException(
                  providerProgress.error ?? 'Access denied',
                  code: StorageException.accessDenied,
                  path: destEntryPath,
                );
              }
            }
            if (providerProgress.state == TransferState.cancelled) {
              cancelToken.cancel();
            }
            // Checked on every provider update, not once per file: a cancel
            // pressed mid-transfer stops the next step instead of waiting for
            // the current file to finish (AGENTS.md §2.5).
            if (cancelToken.isCancelled) break;
          }

          if (cancelToken.isCancelled || itemFailed) {
            await _rollbackTargetTransaction(targetTransaction);
            return;
          }

          if (!itemFailed) {
            currentBytes = item.sourceEntry.size;
            overallBytesTransferred +=
                item.sourceEntry.size - lastReportedBytesForLeaf;
            lastReportedBytesForLeaf = item.sourceEntry.size;
            filesTransferred++;
            speed = rateTracker.addSample(overallBytesTransferred);
            if (item.status == SyncStatus.missing) {
              createdFiles++;
            } else {
              updatedFiles++;
            }
            if (verifyCopies) {
              final verification = await _verificationService.verifyTargets(
                preparedVerifications!,
                cancelToken: cancelToken,
              );
              if (!verification.isVerified) {
                throw StateError(
                  'Hedef mantıksal dosya sayısı doğrulaması başarısız: '
                  '${verification.failures.map((failure) => failure.reason).join('; ')}',
                );
              }
            }
            final commitWarning = await _commitTargetTransaction(
              targetTransaction,
            );
            if (commitWarning != null) warnings.add(commitWarning);
          }
        } catch (error) {
          await _recordRemoteSizeLimitFailure(destProvider, error);
          Object reportedError = error;
          try {
            // No transaction means the guard or the backup failed: the
            // existing target was never touched.
            if (targetTransaction != null) {
              await _rollbackTargetTransaction(targetTransaction);
            }
          } catch (rollbackError) {
            reportedError = StateError(
              '$error; senkronizasyon geri alma başarısız: $rollbackError',
            );
          }
          permissionRecovery ??= _recoveryForTransfer(
            error: reportedError,
            sourceProvider: sourceProvider,
            destProvider: destProvider,
            sourcePaths: [item.sourceEntry.path],
            destinationPath: destProvider.dirname(destEntryPath),
            isMove: false,
            targetPaths: [destEntryPath],
          );
          operationFailed = true;
          if (!itemFailed) {
            failedFiles++;
            failures.add(
              SyncFileFailure(
                relativePath: item.relativePath,
                message: reportedError.toString().split('\n').first,
              ),
            );
          }
          progress.setProgress(
            TransferProgress(
              operation: TransferOperation.sync,
              state: TransferState.inProgress,
              currentFile: FileEntry(
                name:
                    'Hata: ${item.relativePath} — ${reportedError.toString().split('\n').first}',
                path: item.relativePath,
                isDirectory: false,
              ),
              bytesTransferred: currentBytes,
              totalBytes: currentTotal,
              overallBytesTransferred: overallBytesTransferred,
              overallTotalBytes: overallTotalBytes,
              filesTransferred: filesTransferred,
              totalFiles: selectedItems.length,
              speed: speed,
              error: reportedError.toString(),
            ),
          );
        }
      }

      // Directories first and in order, so a leaf never starts before the
      // folders it lives in exist; empty directories and the mkdir step are
      // cheap next to the file copies and stay serial.
      for (final item in selectedItems) {
        if (cancelToken.isCancelled) break;
        if (!item.sourceEntry.isDirectory) continue;
        final directoryPath = destProvider.joinPath(
          destPath,
          item.relativePath,
        );
        try {
          if (!await destProvider.exists(directoryPath)) {
            await destProvider.mkdir(directoryPath);
            createdFiles++;
          } else {
            updatedFiles++;
          }
          filesTransferred++;
          currentFile = item.sourceEntry;
          progress.setProgress(
            TransferProgress(
              operation: TransferOperation.sync,
              state: TransferState.inProgress,
              currentFile: currentFile,
              bytesTransferred: 0,
              totalBytes: 0,
              overallBytesTransferred: overallBytesTransferred,
              overallTotalBytes: overallTotalBytes,
              filesTransferred: filesTransferred,
              totalFiles: selectedItems.length,
              speed: speed,
            ),
          );
        } catch (error) {
          await _recordRemoteSizeLimitFailure(destProvider, error);
          operationFailed = true;
          failedFiles++;
          failures.add(
            SyncFileFailure(
              relativePath: item.relativePath,
              message: error.toString().split('\n').first,
            ),
          );
        }
      }

      if (!cancelToken.isCancelled) {
        await runWithConcurrency(leafItems, leafConcurrency, transferLeaf);
      }

      final state = cancelToken.isCancelled
          ? TransferState.cancelled
          : operationFailed
          ? TransferState.failed
          : TransferState.completed;
      if (state == TransferState.completed) {
        overallBytesTransferred = overallTotalBytes;
        filesTransferred = selectedItems.length;
      }
      final finalProgress = TransferProgress(
        operation: TransferOperation.sync,
        state: state,
        currentFile: currentFile,
        bytesTransferred: currentBytes,
        totalBytes: currentTotal,
        overallBytesTransferred: overallBytesTransferred,
        overallTotalBytes: overallTotalBytes,
        filesTransferred: filesTransferred,
        totalFiles: selectedItems.length,
        speed: speed,
        verification: state == TransferState.completed
            ? TransferVerificationResult(
                status: verifyCopies
                    ? TransferVerificationStatus.verified
                    : TransferVerificationStatus.notRequested,
                expectedFiles: selectedItems.length,
                verifiedFiles: selectedItems.length,
                detail: warnings.isEmpty ? null : warnings.join(' '),
              )
            : TransferVerificationResult(
                status: TransferVerificationStatus.failed,
                expectedFiles: selectedItems.length,
                verifiedFiles: filesTransferred,
                detail: failures.isEmpty ? null : failures.first.message,
              ),
        permissionRecovery: permissionRecovery,
      );
      progress.setProgress(
        state == TransferState.completed && !publishCompletion
            ? finalProgress.copyWith(state: TransferState.inProgress)
            : finalProgress,
      );
    } catch (error) {
      failedFiles++;
      failures.add(
        SyncFileFailure(
          relativePath: currentFile?.path ?? '<operation>',
          message: error.toString().split('\n').first,
        ),
      );
      progress.setProgress(
        TransferProgress(
          operation: TransferOperation.sync,
          state: TransferState.failed,
          error: error.toString(),
          currentFile: currentFile,
          bytesTransferred: currentBytes,
          totalBytes: currentTotal,
          overallBytesTransferred: overallBytesTransferred,
          overallTotalBytes: overallTotalBytes,
          filesTransferred: filesTransferred,
          totalFiles: selectedItems.length,
          speed: speed,
        ),
      );
    } finally {
      _activeTokens.remove(cancelToken);
      _activePauseTokens.remove(pauseToken);
    }
    return SyncExecutionResult(
      createdFiles: createdFiles,
      updatedFiles: updatedFiles,
      failedFiles: failedFiles,
      cancelled: cancelToken.isCancelled,
      transferredBytes: overallBytesTransferred,
      failures: List.unmodifiable(failures),
      verification: cancelToken.isCancelled
          ? null
          : failedFiles == 0
          ? TransferVerificationResult(
              status: verifyCopies
                  ? TransferVerificationStatus.verified
                  : TransferVerificationStatus.notRequested,
              expectedFiles: selectedItems.length,
              verifiedFiles: selectedItems.length,
              detail: warnings.isEmpty ? null : warnings.join(' '),
            )
          : TransferVerificationResult(
              status: TransferVerificationStatus.failed,
              expectedFiles: selectedItems.length,
              verifiedFiles: filesTransferred,
              detail: failures.isEmpty ? null : failures.first.message,
            ),
      permissionRecovery: permissionRecovery,
    );
  }
}

/// A target being written by one operation step: the path, and the backup of
/// the target it replaces (null when the target did not exist).
/// Why a move kept its source; its text is the user-facing reason.
class _MoveSourceKept implements Exception {
  const _MoveSourceKept(this.message);

  final String message;

  @override
  String toString() => message;
}

class _TargetTransaction {
  const _TargetTransaction({
    required this.provider,
    required this.targetPath,
    required this.backupPath,
  });

  final StorageProvider provider;
  final String targetPath;
  final String? backupPath;
}
