import '../../core/storage/inventory/file_tree_inventory.dart';
import '../../core/storage/inventory/file_tree_inventory_service.dart';
import '../../core/storage/models/transfer_progress.dart';
import '../../core/storage/storage_provider.dart';

/// What kind of file a name looks like.
enum FileKind { image, video, audio, document, archive, other }

const _kindExtensions = {
  FileKind.image: {
    'jpg', 'jpeg', 'png', 'gif', 'heic', 'heif', 'webp', 'bmp', 'tif', //
    'tiff', 'svg', 'raw', 'cr2', 'cr3', 'nef', 'arw', 'dng',
  },
  FileKind.video: {
    'mp4',
    'mov',
    'mkv',
    'avi',
    'wmv',
    'm4v',
    'webm',
    'mpg',
    'mpeg',
    '3gp',
  },
  FileKind.audio: {'mp3', 'wav', 'flac', 'aac', 'm4a', 'ogg', 'opus', 'aiff'},
  FileKind.document: {
    'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'odt', 'ods', //
    'odp', 'txt', 'rtf', 'md', 'csv', 'pages', 'numbers', 'key', 'epub',
  },
  FileKind.archive: {
    'zip',
    'rar',
    '7z',
    'tar',
    'gz',
    'tgz',
    'bz2',
    'xz',
    'dmg',
    'iso',
    'pkg',
  },
};

FileKind fileKindOf(String name) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return FileKind.other;
  final extension = name.substring(dot + 1).toLowerCase();
  for (final MapEntry(:key, :value) in _kindExtensions.entries) {
    if (value.contains(extension)) return key;
  }
  return FileKind.other;
}

/// Lower case that keeps Turkish İ/I apart from i/ı.
String _lower(String text) =>
    text.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();

/// What to look for. Every given condition must hold.
class FileQuery {
  const FileQuery({
    this.name,
    this.kind,
    this.minBytes,
    this.maxBytes,
    this.modifiedAfter,
    this.modifiedBefore,
  });

  /// Part of the name, or a pattern with * and ? (`*.pdf`, `rapor*2026*`).
  final String? name;
  final FileKind? kind;
  final int? minBytes;
  final int? maxBytes;
  final DateTime? modifiedAfter;
  final DateTime? modifiedBefore;

  bool get isEmpty =>
      name == null &&
      kind == null &&
      minBytes == null &&
      maxBytes == null &&
      modifiedAfter == null &&
      modifiedBefore == null;

  RegExp? _pattern() {
    final name = this.name;
    if (name == null) return null;
    final text = _lower(name);
    if (!text.contains('*') && !text.contains('?')) return null;
    final source = text
        .split('')
        .map(
          (char) => switch (char) {
            '*' => '.*',
            '?' => '.',
            _ => RegExp.escape(char),
          },
        )
        .join();
    return RegExp('^$source\$');
  }

  /// A matcher for file names, sizes and dates.
  bool Function(String name, int size, DateTime? modified) matcher() {
    final pattern = _pattern();
    final part = name == null ? null : _lower(name!);
    return (fileName, size, modified) {
      final lower = _lower(fileName);
      if (pattern != null && !pattern.hasMatch(lower)) return false;
      if (pattern == null && part != null && !lower.contains(part)) {
        return false;
      }
      if (kind != null && fileKindOf(fileName) != kind) return false;
      if (minBytes != null && size < minBytes!) return false;
      if (maxBytes != null && size > maxBytes!) return false;
      if (modifiedAfter != null &&
          (modified == null || modified.isBefore(modifiedAfter!))) {
        return false;
      }
      if (modifiedBefore != null &&
          (modified == null || !modified.isBefore(modifiedBefore!))) {
        return false;
      }
      return true;
    };
  }
}

class FoundFile {
  const FoundFile({
    required this.path,
    required this.name,
    required this.folder,
    required this.size,
    this.modified,
  });

  final String path;
  final String name;
  final String folder;
  final int size;
  final DateTime? modified;
}

/// Why a scan saw less than the whole folder.
class ScanGaps {
  const ScanGaps({
    this.unreadable = 0,
    this.limitReached = false,
    this.cancelled = false,
  });

  /// Folders or files that could not be read (no permission, gone).
  final int unreadable;

  /// The folder has more entries than one scan looks at.
  final bool limitReached;
  final bool cancelled;

  bool get any => unreadable > 0 || limitReached || cancelled;

  static ScanGaps of(FileTreeInventory inventory) {
    var unreadable = 0;
    var limit = false;
    var cancelled = false;
    for (final issue in inventory.issues) {
      switch (issue.type) {
        case FileTreeInventoryIssueType.scanLimitExceeded:
          limit = true;
        case FileTreeInventoryIssueType.cancelled:
          cancelled = true;
        default:
          unreadable++;
      }
    }
    return ScanGaps(
      unreadable: unreadable,
      limitReached: limit,
      cancelled: cancelled,
    );
  }
}

class FileSearchResult {
  const FileSearchResult({
    required this.files,
    required this.total,
    required this.scanned,
    required this.gaps,
  });

  /// The newest matches first, at most [FileSearch.shown].
  final List<FoundFile> files;

  /// How many files matched in all.
  final int total;

  /// How many files were looked at.
  final int scanned;
  final ScanGaps gaps;
}

/// Where the scan is, for the running card.
class ScanProgress {
  const ScanProgress({required this.files, required this.currentPath});

  final int files;
  final String currentPath;
}

/// A name or path part that is hidden: dot files and dot folders. Searches
/// and analyses look at what the user sees in the panels.
bool _isHidden(String relativePath) => relativePath
    .replaceAll(r'\', '/')
    .split('/')
    .any((part) => part.startsWith('.'));

/// Searches and measures folders through the app's one tree scanner.
class FileSearch {
  const FileSearch();

  static const shown = 50;
  static const _inventory = FileTreeInventoryService();

  Future<FileSearchResult> search(
    StorageProvider provider,
    String root,
    FileQuery query, {
    CancelToken? cancel,
    void Function(ScanProgress progress)? onProgress,
  }) async {
    final matches = query.matcher();
    final found = <FoundFile>[];
    var scanned = 0;
    final inventory = await _inventory.scan(
      provider,
      root,
      cancelToken: cancel,
      onProgress: onProgress == null
          ? null
          : (progress) => onProgress(
              ScanProgress(
                files: progress.filesDiscovered,
                currentPath: progress.currentPath,
              ),
            ),
      onItem: (item) {
        if (item.type != FileTreeEntryType.file) return;
        if (item.hidden || _isHidden(item.relativePath)) return;
        scanned++;
        final name = provider.basename(item.sourcePath);
        if (!matches(name, item.size, item.modified)) return;
        found.add(
          FoundFile(
            path: item.sourcePath,
            name: name,
            folder: provider.dirname(item.sourcePath),
            size: item.size,
            modified: item.modified,
          ),
        );
      },
    );
    found.sort((a, b) {
      final left = a.modified ?? DateTime(0);
      final right = b.modified ?? DateTime(0);
      return right.compareTo(left);
    });
    return FileSearchResult(
      files: found.take(shown).toList(),
      total: found.length,
      scanned: scanned,
      gaps: ScanGaps.of(inventory),
    );
  }

  Future<DiskAnalysis> analyze(
    StorageProvider provider,
    String root, {
    CancelToken? cancel,
    void Function(ScanProgress progress)? onProgress,
  }) async {
    final children = <String, int>{};
    final childIsFolder = <String, bool>{};
    final byKind = <FileKind, int>{};
    final largest = <FoundFile>[];
    var files = 0;
    var bytes = 0;
    var hiddenBytes = 0;
    final inventory = await _inventory.scan(
      provider,
      root,
      cancelToken: cancel,
      onProgress: onProgress == null
          ? null
          : (progress) => onProgress(
              ScanProgress(
                files: progress.filesDiscovered,
                currentPath: progress.currentPath,
              ),
            ),
      onItem: (item) {
        final relative = item.relativePath.replaceAll(r'\', '/');
        if (relative.isEmpty) return;
        final first = relative.split('/').first;
        if (item.type == FileTreeEntryType.directory && first == relative) {
          childIsFolder[first] = true;
          children.putIfAbsent(first, () => 0);
        }
        if (item.type != FileTreeEntryType.file) return;
        files++;
        bytes += item.size;
        children[first] = (children[first] ?? 0) + item.size;
        childIsFolder.putIfAbsent(first, () => first != relative);
        if (item.hidden || _isHidden(relative)) {
          hiddenBytes += item.size;
          return;
        }
        final name = provider.basename(item.sourcePath);
        final kind = fileKindOf(name);
        byKind[kind] = (byKind[kind] ?? 0) + item.size;
        _keepLargest(
          largest,
          FoundFile(
            path: item.sourcePath,
            name: name,
            folder: provider.dirname(item.sourcePath),
            size: item.size,
            modified: item.modified,
          ),
        );
      },
    );
    DiskSpaceInfo? space;
    try {
      space = await provider.getDiskSpaceInfo(root);
    } on StorageException {
      space = null;
    }
    final sortedChildren = [
      for (final MapEntry(:key, :value) in children.entries)
        FolderShare(
          name: key,
          path: provider.joinPath(root, key),
          bytes: value,
          isFolder: childIsFolder[key] ?? false,
        ),
    ]..sort((a, b) => b.bytes.compareTo(a.bytes));
    return DiskAnalysis(
      root: root,
      files: files,
      bytes: bytes,
      hiddenBytes: hiddenBytes,
      children: sortedChildren.take(DiskAnalysis.shownChildren).toList(),
      largest: largest,
      byKind: byKind,
      space: space,
      gaps: ScanGaps.of(inventory),
    );
  }

  static void _keepLargest(List<FoundFile> largest, FoundFile file) {
    if (largest.length == DiskAnalysis.shownLargest &&
        file.size <= largest.last.size) {
      return;
    }
    var index = largest.indexWhere((other) => other.size < file.size);
    if (index < 0) index = largest.length;
    largest.insert(index, file);
    if (largest.length > DiskAnalysis.shownLargest) largest.removeLast();
  }
}

/// One item directly inside the analysed folder and all it holds.
class FolderShare {
  const FolderShare({
    required this.name,
    required this.path,
    required this.bytes,
    required this.isFolder,
  });

  final String name;
  final String path;
  final int bytes;
  final bool isFolder;
}

class DiskAnalysis {
  const DiskAnalysis({
    required this.root,
    required this.files,
    required this.bytes,
    required this.hiddenBytes,
    required this.children,
    required this.largest,
    required this.byKind,
    required this.space,
    required this.gaps,
  });

  static const shownChildren = 10;
  static const shownLargest = 10;

  final String root;
  final int files;
  final int bytes;

  /// Of [bytes], what dot files and dot folders hold.
  final int hiddenBytes;

  /// The biggest items directly inside [root].
  final List<FolderShare> children;

  /// The biggest files, biggest first; hidden files are left out.
  final List<FoundFile> largest;
  final Map<FileKind, int> byKind;

  /// The disk the folder is on; null where the storage cannot tell.
  final DiskSpaceInfo? space;
  final ScanGaps gaps;
}
