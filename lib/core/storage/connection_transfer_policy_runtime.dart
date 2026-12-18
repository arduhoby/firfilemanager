import '../database/app_database.dart';
import '../database/database_models.dart';

/// In-memory view of persisted connection policies. Providers use this shared
/// owner so a settings change affects an already-connected provider's next job.
class ConnectionTransferPolicyRuntime {
  ConnectionTransferPolicyRuntime._();

  static final instance = ConnectionTransferPolicyRuntime._();
  final Map<String, ConnectionTransferPolicy> _policies = {};

  Future<void> ensureLoaded(String connectionId) async {
    if (_policies.containsKey(connectionId)) return;
    _policies[connectionId] = await (await AppDatabase.getInstance())
        .getConnectionTransferPolicy(connectionId);
  }

  ConnectionTransferPolicy forConnection(String connectionId) =>
      _policies[connectionId] ??
      ConnectionTransferPolicy(connectionId: connectionId);

  Future<void> save(ConnectionTransferPolicy policy) async {
    await (await AppDatabase.getInstance()).upsertConnectionTransferPolicy(policy);
    _policies[policy.connectionId] = policy;
  }

  /// Keeps the last server-side size rejection visible in connection
  /// settings without changing the user's split preference.
  Future<void> recordSizeLimitError(String connectionId, Object error) async {
    await save(
      forConnection(connectionId).copyWith(
        lastSizeLimitError: error.toString(),
        updatedAt: DateTime.now(),
      ),
    );
  }
}
