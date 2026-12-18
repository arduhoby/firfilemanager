/// Typed, non-sensitive data persisted by [AppDatabase].
///
/// Passwords, private keys, OAuth tokens, client secrets and other credentials
/// must stay in the platform secure store and are intentionally absent here.
library;

class AppSettingRecord {
  const AppSettingRecord({
    required this.key,
    required this.valueJson,
    required this.updatedAt,
  });

  final String key;
  final String valueJson;
  final DateTime updatedAt;
}

class StoredConnectionProfile {
  const StoredConnectionProfile({
    required this.id,
    required this.name,
    required this.type,
    this.host,
    this.port,
    this.username,
    required this.authMethod,
    required this.defaultPath,
    required this.autoConnect,
    this.color,
    this.icon,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String type;
  final String? host;
  final int? port;
  final String? username;
  final String authMethod;
  final String defaultPath;
  final bool autoConnect;
  final String? color;
  final String? icon;
  final DateTime createdAt;
  final DateTime updatedAt;
}

class ConnectionTransferPolicy {
  const ConnectionTransferPolicy({
    required this.connectionId,
    this.splittingEnabled = false,
    this.partSizeMb = 95,
    this.lastSizeLimitError,
    this.updatedAt,
  }) : assert(partSizeMb >= minPartSizeMb && partSizeMb <= maxPartSizeMb);

  static const int minPartSizeMb = 1;
  static const int maxPartSizeMb = 99;
  static const int defaultPartSizeMb = 95;

  final String connectionId;
  final bool splittingEnabled;
  final int partSizeMb;
  final String? lastSizeLimitError;
  final DateTime? updatedAt;

  ConnectionTransferPolicy copyWith({
    bool? splittingEnabled,
    int? partSizeMb,
    String? lastSizeLimitError,
    bool clearLastSizeLimitError = false,
    DateTime? updatedAt,
  }) {
    return ConnectionTransferPolicy(
      connectionId: connectionId,
      splittingEnabled: splittingEnabled ?? this.splittingEnabled,
      partSizeMb: partSizeMb ?? this.partSizeMb,
      lastSizeLimitError: clearLastSizeLimitError
          ? null
          : (lastSizeLimitError ?? this.lastSizeLimitError),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class OperationJobRecord {
  const OperationJobRecord({
    required this.id,
    required this.type,
    required this.state,
    required this.sourceJson,
    required this.destinationJson,
    required this.progressJson,
    required this.priority,
    this.waitingReason,
    required this.createdAt,
    this.startedAt,
    this.completedAt,
    this.error,
  });

  final String id;
  final String type;
  final String state;
  final String sourceJson;
  final String destinationJson;
  final String progressJson;
  final int priority;
  final String? waitingReason;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? completedAt;
  final String? error;
}

class OperationHistoryRecord {
  const OperationHistoryRecord({
    this.id,
    required this.operationId,
    required this.eventType,
    required this.detailJson,
    required this.createdAt,
  });

  final int? id;
  final String operationId;
  final String eventType;
  final String detailJson;
  final DateTime createdAt;
}
