/// FIFO scheduler for independent file operations.
library;

import 'dart:async';

import 'operation_job.dart';
import 'resource_lock_manager.dart';

class OperationScheduler {
  OperationScheduler({
    int maxConcurrentJobs = 2,
    ResourceLockManager? lockManager,
  }) : assert(maxConcurrentJobs > 0),
       _maxConcurrentJobs = maxConcurrentJobs,
       _lockManager = lockManager ?? ResourceLockManager();

  final int _maxConcurrentJobs;
  final ResourceLockManager _lockManager;
  final List<_ScheduledJob> _queue = [];
  final Map<String, _ScheduledJob> _jobs = {};
  final StreamController<List<OperationJobSnapshot>> _states =
      StreamController.broadcast(sync: true);
  var _running = 0;
  var _closed = false;

  Stream<List<OperationJobSnapshot>> get states => _states.stream;
  List<OperationJobSnapshot> get snapshot =>
      List.unmodifiable(_jobs.values.map((entry) => entry.snapshot));

  OperationJobHandle submit(OperationJob job) {
    if (_closed) {
      throw StateError('OperationScheduler has been disposed.');
    }
    if (_jobs.containsKey(job.id)) {
      throw StateError('Duplicate operation id: ${job.id}');
    }
    final scheduled = _ScheduledJob(job);
    _jobs[job.id] = scheduled;
    _queue.add(scheduled);
    _emit();
    _pump();
    return OperationJobHandle(job.id, scheduled.completer.future);
  }

  bool cancel(String jobId) {
    final scheduled = _jobs[jobId];
    if (scheduled == null || scheduled.isTerminal) return false;
    scheduled.cancelled = true;
    if (scheduled.started) {
      scheduled.snapshot = scheduled.snapshot.copyWith(
        state: OperationJobState.cancelling,
      );
    } else {
      _queue.remove(scheduled);
      scheduled.snapshot = scheduled.snapshot.copyWith(
        state: OperationJobState.cancelled,
        waitingForJobId: null,
      );
      scheduled.completer.complete(scheduled.snapshot);
    }
    _emit();
    _pump();
    return true;
  }

  /// Cancels all active and scheduled operations.
  void cancelAll() {
    for (final scheduled in List<_ScheduledJob>.of(_jobs.values)) {
      if (!scheduled.isTerminal) {
        cancel(scheduled.job.id);
      }
    }
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final job in List<_ScheduledJob>.of(_queue)) {
      cancel(job.job.id);
    }
    await _states.close();
  }

  void _pump() {
    if (_closed) return;
    _queue.removeWhere((scheduled) => scheduled.cancelled);
    _pumpLightweight();
    while (_running < _maxConcurrentJobs) {
      final next = _queue.where((s) => !s.job.lightweight).firstOrNull;
      if (next == null) return;
      final blocker =
          _lockManager.firstBlocker(next.job.claims) ??
          _earlierQueuedBlocker(next);
      if (blocker != null) {
        next.snapshot = next.snapshot.copyWith(
          state: OperationJobState.waitingForResources,
          waitingForJobId: blocker,
        );
        _emit();
        // Strict FIFO fairness: a later job cannot leapfrog this one.
        return;
      }
      final locks = _lockManager.tryAcquire(next.job.id, next.job.claims);
      if (locks == null) {
        return; // Defensive: ownership changed only synchronously.
      }
      _queue.remove(next);
      _start(next, locks);
    }
  }

  /// Starts every lightweight job whose resources are free. It does not wait
  /// for a slot and may pass earlier jobs, but never one (running or queued
  /// earlier) that claims a conflicting resource.
  void _pumpLightweight() {
    for (final next in List<_ScheduledJob>.of(_queue)) {
      if (!next.job.lightweight) continue;
      final blocker =
          _lockManager.firstBlocker(next.job.claims) ??
          _earlierQueuedBlocker(next);
      if (blocker != null) {
        if (next.snapshot.state != OperationJobState.waitingForResources ||
            next.snapshot.waitingForJobId != blocker) {
          next.snapshot = next.snapshot.copyWith(
            state: OperationJobState.waitingForResources,
            waitingForJobId: blocker,
          );
          _emit();
        }
        continue;
      }
      final locks = _lockManager.tryAcquire(next.job.id, next.job.claims);
      if (locks == null) continue;
      _queue.remove(next);
      _start(next, locks);
    }
  }

  /// The id of a job queued before [job] whose claims conflict with it.
  String? _earlierQueuedBlocker(_ScheduledJob job) {
    for (final earlier in _queue) {
      if (identical(earlier, job)) return null;
      for (final requested in job.job.claims) {
        if (earlier.job.claims.any(requested.conflictsWith)) {
          return earlier.job.id;
        }
      }
    }
    return null;
  }

  void _start(_ScheduledJob scheduled, ResourceLockHandle locks) {
    scheduled.started = true;
    if (!scheduled.job.lightweight) _running++;
    scheduled.snapshot = scheduled.snapshot.copyWith(
      state: OperationJobState.running,
      waitingForJobId: null,
    );
    _emit();
    unawaited(_run(scheduled, locks));
  }

  Future<void> _run(_ScheduledJob scheduled, ResourceLockHandle locks) async {
    try {
      if (scheduled.cancelled) throw const OperationCancelledException();
      await scheduled.job.run(
        OperationExecutionContext.withCancellation(
          () => scheduled.cancelled,
          onProgress: ({required transferredBytes, required totalBytes}) {
            scheduled.snapshot = scheduled.snapshot.copyWith(
              transferredBytes: transferredBytes,
              totalBytes: totalBytes,
            );
            _emit();
          },
        ),
      );
      scheduled.snapshot = scheduled.snapshot.copyWith(
        state: scheduled.cancelled
            ? OperationJobState.cancelled
            : OperationJobState.completed,
      );
    } on OperationCancelledException {
      scheduled.snapshot = scheduled.snapshot.copyWith(
        state: OperationJobState.cancelled,
      );
    } catch (error) {
      scheduled.snapshot = scheduled.snapshot.copyWith(
        state: scheduled.cancelled
            ? OperationJobState.cancelled
            : OperationJobState.failed,
        error: scheduled.cancelled ? null : error.toString(),
      );
    } finally {
      locks.release();
      if (!scheduled.job.lightweight) _running--;
      if (!scheduled.completer.isCompleted) {
        scheduled.completer.complete(scheduled.snapshot);
      }
      _emit();
      _pump();
    }
  }

  void _emit() {
    if (!_closed) _states.add(snapshot);
  }
}

class _ScheduledJob {
  _ScheduledJob(this.job)
    : snapshot = OperationJobSnapshot(
        id: job.id,
        type: job.type,
        label: job.label,
        state: OperationJobState.queued,
        source: job.source,
        target: job.target,
        sourceProviderId: job.sourceProviderId,
        targetProviderId: job.targetProviderId,
      );

  final OperationJob job;
  final Completer<OperationJobSnapshot> completer = Completer();
  OperationJobSnapshot snapshot;
  var started = false;
  var cancelled = false;

  bool get isTerminal => switch (snapshot.state) {
    OperationJobState.cancelled ||
    OperationJobState.completed ||
    OperationJobState.failed => true,
    _ => false,
  };
}
