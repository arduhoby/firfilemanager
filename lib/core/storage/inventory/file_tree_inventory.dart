import '../storage_provider.dart';

enum FileTreeEntryType { file, directory, symbolicLink }

enum FileTreeInventoryIssueType {
  unreadable,
  brokenLink,
  cycleDetected,
  changedDuringScan,
  scanLimitExceeded,
  cancelled,
}

/// A snapshot emitted while the canonical inventory service is discovering a
/// tree.  Totals deliberately describe what has been discovered so far: a
/// recursive provider cannot know the final total until its scan completes.
class FileTreeInventoryProgress {
  const FileTreeInventoryProgress({
    required this.currentPath,
    required this.entriesDiscovered,
    required this.filesDiscovered,
    required this.directoriesDiscovered,
    required this.bytesDiscovered,
    required this.elapsed,
  });

  final String currentPath;
  final int entriesDiscovered;
  final int filesDiscovered;
  final int directoriesDiscovered;
  final int bytesDiscovered;
  final Duration elapsed;
}

class FileTreeInventoryItem {
  const FileTreeInventoryItem({
    required this.provider,
    required this.sourcePath,
    required this.relativePath,
    required this.type,
    required this.size,
    required this.modified,
    required this.hidden,
    this.symbolicLinkTarget,
    this.resolvedTargetIdentity,
  });

  /// Provider and path are kept together so execution never has to recreate a
  /// second directory walk from a display-only relative path.
  final StorageProvider provider;
  final String sourcePath;
  final String relativePath;
  final FileTreeEntryType type;
  final int size;
  final DateTime? modified;
  final bool hidden;
  final String? symbolicLinkTarget;
  final String? resolvedTargetIdentity;
}

/// An entry the walk saw but leaves out of the copy on purpose, such as a
/// Unix socket or a named pipe: it has no content that can be read as a file.
class FileTreeInventorySkip {
  const FileTreeInventorySkip({
    required this.relativePath,
    required this.reason,
  });

  final String relativePath;
  final String reason;
}

class FileTreeInventoryIssue {
  const FileTreeInventoryIssue({
    required this.relativePath,
    required this.type,
    required this.message,
    this.errorCode,
  });

  final String relativePath;
  final FileTreeInventoryIssueType type;
  final String message;
  final int? errorCode;
}

class FileTreeInventory {
  FileTreeInventory({
    required this.rootPath,
    required List<FileTreeInventoryItem> items,
    required List<FileTreeInventoryIssue> issues,
    List<FileTreeInventorySkip> skipped = const [],
    required this.startedAt,
    required this.completedAt,
  }) : items = List.unmodifiable(items),
       issues = List.unmodifiable(issues),
       skipped = List.unmodifiable(skipped);

  final String rootPath;
  final List<FileTreeInventoryItem> items;
  final List<FileTreeInventoryIssue> issues;
  final List<FileTreeInventorySkip> skipped;
  final DateTime startedAt;
  final DateTime completedAt;

  int get fileCount =>
      items.where((item) => item.type == FileTreeEntryType.file).length;
  int get directoryCount =>
      items.where((item) => item.type == FileTreeEntryType.directory).length;
  int get symbolicLinkCount =>
      items.where((item) => item.symbolicLinkTarget != null).length;
  int get logicalFileCount =>
      items.where((item) => item.type != FileTreeEntryType.directory).length;
  int get hiddenCount => items.where((item) => item.hidden).length;

  /// Links whose resolved local target is outside the selected root. They are
  /// included under the visible link path, but remain explicitly reportable.
  int get externalLinkTargetCount {
    final normalizedRoot = rootPath
        .replaceAll('\\', '/')
        .replaceFirst(RegExp(r'/+$'), '');
    final rootPrefix = '$normalizedRoot/';
    return items.where((item) {
      final target = item.resolvedTargetIdentity;
      if (target == null) return false;
      final normalizedTarget = target.replaceAll('\\', '/');
      return normalizedTarget != normalizedRoot &&
          !normalizedTarget.startsWith(rootPrefix);
    }).length;
  }

  int get totalLogicalBytes => items
      .where((item) => item.type != FileTreeEntryType.directory)
      .fold(0, (total, item) => total + item.size);
  bool get isComplete => issues.isEmpty;

  Map<String, FileTreeInventoryItem> get byRelativePath => {
    for (final item in items) item.relativePath: item,
  };
}

class FileTreeInventoryOptions {
  const FileTreeInventoryOptions({
    this.followSymbolicLinks = false,
    this.maxEntries = 200000,
    this.maxDepth = 256,
  });

  final bool followSymbolicLinks;
  final int maxEntries;
  final int maxDepth;
}
