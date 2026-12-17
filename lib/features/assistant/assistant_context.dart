import '../../core/storage/storage_provider.dart';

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
  });

  final AssistantPanel active;
  final AssistantPanel? other;

  /// This computer's file system, for "~" and the home folders.
  final StorageProvider local;
}
