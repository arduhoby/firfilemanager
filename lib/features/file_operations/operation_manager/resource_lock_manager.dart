/// Canonical in-memory lock owner for file-operation resources.
library;

import 'operation_resource.dart';

class ResourceLockManager {
  final Map<String, List<ResourceClaim>> _claimsByJob = {};

  /// Atomically acquires all [claims] or none. Sorting is deterministic, so a
  /// caller can never hold a partial set while waiting for another lock.
  ResourceLockHandle? tryAcquire(String jobId, Iterable<ResourceClaim> claims) {
    if (_claimsByJob.containsKey(jobId)) {
      throw StateError('Job "$jobId" already owns resource locks.');
    }
    final sorted = List<ResourceClaim>.of(claims)..sort();
    final blocker = firstBlocker(sorted);
    if (blocker != null) return null;
    _claimsByJob[jobId] = sorted;
    return ResourceLockHandle._(this, jobId);
  }

  /// The first FIFO-relevant job holding a conflicting claim, if any.
  String? firstBlocker(Iterable<ResourceClaim> claims) {
    for (final entry in _claimsByJob.entries) {
      for (final requested in claims) {
        if (entry.value.any(requested.conflictsWith)) return entry.key;
      }
    }
    return null;
  }

  bool isLocked(String jobId) => _claimsByJob.containsKey(jobId);

  void _release(String jobId) {
    _claimsByJob.remove(jobId);
  }
}

class ResourceLockHandle {
  ResourceLockHandle._(this._manager, this.jobId);

  final ResourceLockManager _manager;
  final String jobId;
  var _released = false;

  void release() {
    if (_released) return;
    _released = true;
    _manager._release(jobId);
  }
}
