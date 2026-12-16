/// The typed, UI-independent contract for a file operation.
library;

import 'operation_resource.dart';

enum OperationType {
  copy,
  move,
  delete,
  rename,
  createFolder,
  createFile,
  synchronize,
  compress,
  extract,
  split,
  merge,
}

enum OperationJobState {
  queued,
  waitingForResources,
  running,
  cancelling,
  cancelled,
  completed,
  failed,
}

/// A unit of work submitted to [OperationScheduler].
class OperationJob {
  const OperationJob({
    required this.id,
    required this.type,
    required this.label,
    required this.claims,
    required this.run,
    this.source,
    this.target,
    this.sourceProviderId,
    this.targetProviderId,
    this.lightweight = false,
  });

  final String id;
  final OperationType type;
  final String label;
  final List<ResourceClaim> claims;
  final Future<void> Function(OperationExecutionContext context) run;
  final String? source;
  final String? target;

  /// The connections the job reads from and writes to (a profile id, or
  /// `local`), so the progress display can draw its route. Display only:
  /// locking goes by [claims].
  final String? sourceProviderId;
  final String? targetProviderId;

  /// A short metadata-only job (rename, create folder, create file). It does
  /// not take one of the scheduler's concurrent slots and may start before
  /// earlier queued jobs, but only when neither a running job nor an earlier
  /// queued job claims a conflicting resource.
  final bool lightweight;
}

/// A cancellation token supplied to an operation implementation.
class OperationExecutionContext {
  OperationExecutionContext.withCancellation(
    this._isCancelled, {
    OperationProgressReporter? onProgress,
  }) : _onProgress = onProgress;

  final bool Function() _isCancelled;
  final OperationProgressReporter? _onProgress;

  bool get isCancelled => _isCancelled();

  void throwIfCancelled() {
    if (isCancelled) throw const OperationCancelledException();
  }

  void reportProgress({
    required int transferredBytes,
    required int totalBytes,
  }) {
    if (transferredBytes < 0 ||
        totalBytes < 0 ||
        transferredBytes > totalBytes) {
      throw ArgumentError.value(
        transferredBytes,
        'transferredBytes',
        'must be between zero and totalBytes',
      );
    }
    _onProgress?.call(
      transferredBytes: transferredBytes,
      totalBytes: totalBytes,
    );
  }
}

typedef OperationProgressReporter =
    void Function({required int transferredBytes, required int totalBytes});

class OperationCancelledException implements Exception {
  const OperationCancelledException();

  @override
  String toString() => 'Operation was cancelled.';
}

/// An immutable state emitted by the scheduler. `error` is intentionally a
/// string so the operation center can persist/display it without retaining an
/// exception object.
class OperationJobSnapshot {
  const OperationJobSnapshot({
    required this.id,
    required this.type,
    required this.label,
    required this.state,
    this.source,
    this.target,
    this.sourceProviderId,
    this.targetProviderId,
    this.transferredBytes = 0,
    this.totalBytes,
    this.waitingForJobId,
    this.error,
  });

  final String id;
  final OperationType type;
  final String label;
  final OperationJobState state;
  final String? source;
  final String? target;
  final String? sourceProviderId;
  final String? targetProviderId;
  final int transferredBytes;
  final int? totalBytes;
  final String? waitingForJobId;
  final String? error;

  double? get progress => totalBytes == null
      ? null
      : totalBytes == 0
      ? 1
      : transferredBytes / totalBytes!;

  String? get errorSummary => error;

  String? get waitingReason {
    if (waitingForJobId != null) {
      return 'Kaynak kullanımı için bekleniyor (İşlem: $waitingForJobId)';
    }
    if (state == OperationJobState.waitingForResources) {
      return 'Kaynak kullanımı için bekleniyor';
    }
    return null;
  }

  bool get isTerminal => switch (state) {
    OperationJobState.cancelled ||
    OperationJobState.completed ||
    OperationJobState.failed => true,
    _ => false,
  };

  OperationJobSnapshot copyWith({
    OperationJobState? state,
    int? transferredBytes,
    Object? totalBytes = _unset,
    Object? waitingForJobId = _unset,
    Object? error = _unset,
  }) => OperationJobSnapshot(
    id: id,
    type: type,
    label: label,
    state: state ?? this.state,
    source: source,
    target: target,
    sourceProviderId: sourceProviderId,
    targetProviderId: targetProviderId,
    transferredBytes: transferredBytes ?? this.transferredBytes,
    totalBytes: identical(totalBytes, _unset)
        ? this.totalBytes
        : totalBytes as int?,
    waitingForJobId: identical(waitingForJobId, _unset)
        ? this.waitingForJobId
        : waitingForJobId as String?,
    error: identical(error, _unset) ? this.error : error as String?,
  );
}

const _unset = Object();

/// Returned immediately when a job is submitted.
class OperationJobHandle {
  const OperationJobHandle(this.id, this.completion);

  final String id;
  final Future<OperationJobSnapshot> completion;
}
