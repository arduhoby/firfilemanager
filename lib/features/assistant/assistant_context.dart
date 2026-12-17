import '../../core/platform/mole.dart';
import '../../core/platform/package_manager.dart';
import '../../core/settings/settings_provider.dart';
import '../../core/storage/models/connection_profile.dart';
import '../../core/storage/storage_provider.dart';
import '../file_operations/sync_job_models.dart';

/// A panel as the assistant sees it: the storage it shows and its folder.
class AssistantPanel {
  const AssistantPanel({required this.provider, required this.path});

  final StorageProvider provider;
  final String path;
}

/// Where the user is when they ask: relative paths start from the active
/// panel, and the other panel is a likely destination.
class AssistantContext {
  const AssistantContext({
    required this.active,
    required this.local,
    this.other,
    this.numbered = const [],
    this.syncJobs = const [],
    this.syncReports = const [],
    this.connections = const [],
    this.settings,
    this.packageManager = _none,
    this.mole = _noMole,
  });

  final AssistantPanel active;
  final AssistantPanel? other;

  /// The panels in the order they are shown: the first is "panel 1". A
  /// panel whose connection dropped is null.
  final List<AssistantPanel?> numbered;

  /// This computer's file system, for "~" and the home folders.
  final StorageProvider local;

  /// The saved synchronization jobs, for running and reporting on them.
  final List<SyncJob> syncJobs;

  /// Their run reports, newest first.
  final List<SyncRunReport> syncReports;

  /// The saved connections; their passwords stay in the keychain.
  final List<ConnectionProfile> connections;

  /// The app's settings now; null where none are known (tests).
  final SettingsState? settings;

  /// This computer's package manager, looked up when first needed.
  final Future<PackageManager?> Function() packageManager;

  static Future<PackageManager?> _none() async => null;

  /// Mole, when it is installed.
  final Mole? Function() mole;

  static Mole? _noMole() => null;
}
