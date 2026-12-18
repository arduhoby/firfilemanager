import 'dart:async';

import '../../core/storage/inventory/file_tree_inventory.dart';
import '../../core/storage/inventory/file_tree_inventory_service.dart';
import '../../core/storage/models/file_entry.dart';
import '../../core/storage/models/transfer_progress.dart';
import '../../core/storage/storage_provider.dart';
import '../../core/utils/worker_pool.dart';

/// One streamed discovery result: a file that is already known to be copied.
class StreamedTransferFile {
  const StreamedTransferFile({
    required this.entry,
    required this.relativePath,
    required this.symbolicLinkTarget,
  });

  /// A leaf the transfer pipeline can copy right away.
  final FileEntry entry;

  /// Path relative to the selected root, used to rebuild the destination tree.
  final String relativePath;

  final String? symbolicLinkTarget;
}

/// Incremental source discovery for one selected root.
///
/// The transfer pipeline starts copying the first [StreamedTransferFile] as
/// soon as it arrives; it never waits for the whole tree to be walked. Totals
/// therefore grow while the transfer runs instead of blocking it, which is the
/// behaviour the operation UI reports as "preparing".
class StreamingTransferPlan {
  StreamingTransferPlan._(this.root, {required this.skipSymbolicLinks});

  final FileEntry root;

  /// True when the destination cannot hold a symbolic link (SMB, WebDAV,
  /// cloud): links are then left out and reported instead of failing the copy.
  final bool skipSymbolicLinks;

  /// Entries left out of the copy on purpose, relative to the selected root
  /// (a selected file or link is named by itself). Complete once [walkDone]
  /// has completed.
  List<FileTreeInventorySkip> get skipped => [
    ..._skipped,
    ...?_inventory?.skipped,
  ];
  final List<FileTreeInventorySkip> _skipped = <FileTreeInventorySkip>[];
  final StreamController<StreamedTransferFile> _files =
      StreamController<StreamedTransferFile>();
  final Completer<void> _walkDone = Completer<void>();

  /// Emits each discovered leaf exactly once, then closes.
  Stream<StreamedTransferFile> get files => _files.stream;

  /// Directory items (root first) discovered so far, shallowest first.
  ///
  /// Read after [walkDone] completes for the final, complete list.
  List<FileTreeInventoryItem> get directories =>
      List<FileTreeInventoryItem>.unmodifiable(_directories);
  final List<FileTreeInventoryItem> _directories = <FileTreeInventoryItem>[];

  /// Every non-directory item discovered so far, in discovery order.
  List<FileTreeInventoryItem> get manifestFiles =>
      List<FileTreeInventoryItem>.unmodifiable(_manifestFiles);
  final List<FileTreeInventoryItem> _manifestFiles = <FileTreeInventoryItem>[];

  int get discoveredBytes => _discoveredBytes;
  int _discoveredBytes = 0;

  int get discoveredFiles => _discoveredFiles;
  int _discoveredFiles = 0;

  /// Completes when the source walk for this root has finished (or failed).
  Future<void> get walkDone => _walkDone.future;

  /// The walk's own issue list; non-empty means the source is unreadable.
  FileTreeInventory? get inventory => _inventory;
  FileTreeInventory? _inventory;

  bool get isWalkComplete => _walkDone.isCompleted;

  /// The files the transfer pipeline must copy, in discovery order.
  List<FileEntry> get leaves => List<FileEntry>.unmodifiable(_leaves);
  final List<FileEntry> _leaves = <FileEntry>[];

  static Future<StreamingTransferPlan> start(
    StorageProvider provider,
    FileEntry root, {
    required FileTreeInventoryService inventoryService,
    CancelToken? cancelToken,
    void Function(FileTreeInventoryProgress progress)? onProgress,
    bool skipSymbolicLinks = false,
  }) async => startOne(
    provider,
    root,
    inventoryService: inventoryService,
    cancelToken: cancelToken,
    onProgress: onProgress,
    skipSymbolicLinks: skipSymbolicLinks,
  );

  /// Starts discovery for several selected roots at once.
  ///
  /// Roots are independent, so a folder next to a file must not wait for the
  /// file's classification. Results keep the order of [roots].
  static Future<List<StreamingTransferPlan?>> startAll<K>(
    StorageProvider provider,
    List<(K, FileEntry)> roots, {
    required FileTreeInventoryService inventoryService,
    CancelToken? cancelToken,
    void Function(FileTreeInventoryProgress progress)? onProgress,
    required int concurrency,
    bool skipSymbolicLinks = false,
  }) async {
    final results = List<StreamingTransferPlan?>.filled(roots.length, null);
    await runWithConcurrency(
      List<int>.generate(roots.length, (index) => index),
      concurrency,
      (index) async {
        if (cancelToken?.isCancelled ?? false) return;
        results[index] = await startOne(
          provider,
          roots[index].$2,
          inventoryService: inventoryService,
          cancelToken: cancelToken,
          onProgress: onProgress,
          skipSymbolicLinks: skipSymbolicLinks,
        );
      },
    );
    return results;
  }

  /// Starts discovery for one selected root: a directory walk is started in the
  /// background and this returns at once, a file is classified first.
  static Future<StreamingTransferPlan> startOne(
    StorageProvider provider,
    FileEntry root, {
    required FileTreeInventoryService inventoryService,
    CancelToken? cancelToken,
    void Function(FileTreeInventoryProgress progress)? onProgress,
    bool skipSymbolicLinks = false,
  }) async {
    final plan = StreamingTransferPlan._(
      root,
      skipSymbolicLinks: skipSymbolicLinks,
    );
    if (root.isDirectory && !root.symlink) {
      unawaited(
        plan._walk(
          provider,
          inventoryService: inventoryService,
          cancelToken: cancelToken,
          onProgress: onProgress,
        ),
      );
      return plan;
    }

    // A selected file or link is its own transfer unit: one provider `stat`
    // confirms what it is, then it is queued and copied immediately.
    var selected = root;
    final classification = await _classify(provider, root);
    if (classification.type == FileTreeEntryType.symbolicLink) {
      selected = FileEntry(
        name: root.name,
        path: root.path,
        isDirectory: false,
        size: root.size,
        modified: root.modified,
        hidden: root.hidden,
        symlink: true,
        symlinkTarget: classification.symbolicLinkTarget,
      );
    }
    plan._addLeaf(
      provider,
      FileTreeInventoryItem(
        provider: provider,
        sourcePath: selected.path,
        relativePath: provider.basename(selected.path),
        type: classification.type,
        size: selected.size,
        modified: selected.modified,
        hidden: selected.hidden,
        symbolicLinkTarget: selected.symlinkTarget,
        resolvedTargetIdentity: null,
      ),
    );
    plan._finishWalk();
    return plan;
  }

  /// Asks the provider what [root] really is, without letting a slow provider
  /// delay a transfer the caller already selected.
  static Future<_RootClassification> _classify(
    StorageProvider provider,
    FileEntry root,
  ) async {
    try {
      final entry = await provider
          .stat(root.path)
          .timeout(_classificationTimeout);
      return _RootClassification(
        type: entry.symlink
            ? FileTreeEntryType.symbolicLink
            : entry.isDirectory
            ? FileTreeEntryType.directory
            : FileTreeEntryType.file,
        symbolicLinkTarget: entry.symlinkTarget,
      );
    } catch (_) {
      // Not being able to read one selected entry is reported by the copy
      // itself, which is where the user sees a per-item failure.
      return _RootClassification(
        type: root.symlink
            ? FileTreeEntryType.symbolicLink
            : FileTreeEntryType.file,
        symbolicLinkTarget: root.symlinkTarget,
      );
    }
  }

  void _addLeaf(StorageProvider provider, FileTreeInventoryItem item) {
    if (skipSymbolicLinks && item.type == FileTreeEntryType.symbolicLink) {
      _skipped.add(
        FileTreeInventorySkip(
          relativePath: item.relativePath,
          reason: 'sembolik link; hedef link desteklemiyor',
        ),
      );
      return;
    }
    _manifestFiles.add(item);
    _discoveredBytes += item.size;
    _discoveredFiles++;
    final entry = FileEntry(
      name: provider.basename(item.sourcePath),
      path: item.sourcePath,
      isDirectory: false,
      size: item.size,
      modified: item.modified,
      hidden: item.hidden,
      symlink: item.type == FileTreeEntryType.symbolicLink,
      symlinkTarget: item.symbolicLinkTarget,
    );
    _leaves.add(entry);
    if (!_files.isClosed) {
      _files.add(
        StreamedTransferFile(
          entry: entry,
          relativePath: item.relativePath,
          symbolicLinkTarget: item.symbolicLinkTarget,
        ),
      );
    }
  }

  /// Signals that discovery is over.
  ///
  /// The stream is closed on a later microtask: closing it here would wait for
  /// a listener that the caller has not attached yet (the plan is created
  /// before the transfer stream is consumed).
  void _finishWalk() {
    if (!_walkDone.isCompleted) _walkDone.complete();
    if (_files.isClosed) return;
    scheduleMicrotask(() {
      if (!_files.isClosed) unawaited(_files.close());
    });
  }

  Future<void> _walk(
    StorageProvider provider, {
    required FileTreeInventoryService inventoryService,
    CancelToken? cancelToken,
    void Function(FileTreeInventoryProgress progress)? onProgress,
  }) async {
    try {
      final inventory = await inventoryService.scan(
        provider,
        root.path,
        options: const FileTreeInventoryOptions(followSymbolicLinks: false),
        cancelToken: cancelToken,
        onProgress: onProgress,
        onItem: (item) {
          if (item.type == FileTreeEntryType.directory) {
            _directories.add(item);
            return;
          }
          _addLeaf(provider, item);
        },
      );
      _inventory = inventory;
    } catch (error, stackTrace) {
      if (!_walkDone.isCompleted) {
        _walkDone.completeError(error, stackTrace);
      }
      if (!_files.isClosed) await _files.close();
      return;
    }
    _finishWalk();
  }

  /// Releases the stream when a caller stops consuming early (cancel/failure).
  Future<void> dispose() async {
    if (!_files.isClosed) await _files.close();
  }
}

const Duration _classificationTimeout = Duration(seconds: 2);

class _RootClassification {
  const _RootClassification({required this.type, this.symbolicLinkTarget});

  final FileTreeEntryType type;
  final String? symbolicLinkTarget;
}
