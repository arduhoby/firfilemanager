import 'dart:math' as math;

enum ArchiveFormat { zip, tar, tarGz }

enum ArchiveManifestItemType { file, directory, symbolicLink }

/// Names left out of an archive at any depth: a matching folder is skipped
/// with everything in it. A name may use "*" and "?"; case is ignored.
class ArchiveExclusion {
  ArchiveExclusion(Iterable<String> names)
    : names = List.unmodifiable(names),
      _patterns = [for (final name in names) _pattern(name)];

  static final none = ArchiveExclusion(const []);

  final List<String> names;
  final List<RegExp> _patterns;

  bool get isEmpty => names.isEmpty;

  bool matches(String name) =>
      _patterns.any((pattern) => pattern.hasMatch(name));

  /// Whether a path below an archived folder ("a/build/x.o") lies in an
  /// excluded item. Both separators are accepted.
  bool excludesPath(String relativePath) =>
      relativePath.split(RegExp(r'[\\/]')).any(matches);

  static RegExp _pattern(String name) => RegExp(
    '^${RegExp.escape(name).replaceAll(r'\*', '.*').replaceAll(r'\?', '.')}\$',
    caseSensitive: false,
  );
}

/// Immutable source snapshot shared by preflight, compression and fan-out.
class ArchiveManifest {
  ArchiveManifest(Iterable<ArchiveManifestItem> source)
    : items = List.unmodifiable(source) {
    totalFiles = items.where((item) => !item.isDirectory).length;
    totalBytes = items.fold<int>(0, (sum, item) => sum + item.size);
  }

  final List<ArchiveManifestItem> items;
  late final int totalFiles;
  late final int totalBytes;
}

class ArchiveManifestItem {
  const ArchiveManifestItem({
    required this.filePath,
    required this.archivePath,
    required this.size,
    required this.type,
    this.symbolicLink,
  });

  final String filePath;
  final String archivePath;
  final int size;
  final ArchiveManifestItemType type;
  final String? symbolicLink;

  bool get isDirectory => type == ArchiveManifestItemType.directory;
  bool get isSymbolicLink => type == ArchiveManifestItemType.symbolicLink;
}

/// The current archive writer consumes paths from the local filesystem.
///
/// Remote providers must be staged through an explicit implementation before
/// they can be compressed; falling back to an empty local manifest is unsafe.
class ArchiveSourceNotSupportedException implements Exception {
  const ArchiveSourceNotSupportedException(this.providerName);

  final String providerName;

  @override
  String toString() =>
      'Bu kaynak için arşiv oluşturma henüz desteklenmiyor: $providerName.';
}

/// Discovery completed with one or more failures, so an archive would be
/// incomplete if creation continued.
class ArchiveInventoryIncompleteException implements Exception {
  const ArchiveInventoryIncompleteException(this.issueCount);

  final int issueCount;

  @override
  String toString() =>
      'Arşiv kaynak envanteri tamamlanamadı ($issueCount sorun).';
}

/// Conservative workspace required before an archive is created.
class ArchiveSpacePolicy {
  static const int minimumSafetyBytes = 512 * 1024 * 1024;

  static int requiredBytes(int sourceBytes, {required ArchiveFormat format}) {
    final safety = math.max(minimumSafetyBytes, (sourceBytes * 0.05).ceil());
    // TAR.GZ is produced through a temporary streaming TAR so neither the
    // source nor the archive is ever accumulated in memory.
    final temporaryTarBytes = format == ArchiveFormat.tarGz ? sourceBytes : 0;
    return sourceBytes + temporaryTarBytes + safety;
  }
}

class ArchiveInsufficientSpaceException implements Exception {
  const ArchiveInsufficientSpaceException({
    required this.path,
    required this.requiredBytes,
    required this.availableBytes,
  });

  final String path;
  final int requiredBytes;
  final int availableBytes;

  @override
  String toString() =>
      'Hedef disk alanı yetersiz: $path '
      '(gerekli: $requiredBytes bayt, kullanılabilir: $availableBytes bayt).';
}

class ArchiveSpaceUnavailableException implements Exception {
  const ArchiveSpaceUnavailableException(this.path);

  final String path;

  @override
  String toString() => 'Hedef diskin boş alanı ölçülemedi: $path';
}
