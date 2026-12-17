import 'package:path/path.dart' as p;

import '../../core/storage/models/file_entry.dart';
import '../../core/storage/storage_provider.dart';
import 'assistant_context.dart';

/// A path the model wrote, found on a storage.
class ResolvedPath {
  const ResolvedPath(this.provider, this.path, [this.entry]);

  final StorageProvider provider;
  final String path;

  /// The item at [path]; null when nothing is there yet.
  final FileEntry? entry;
}

/// Turns the paths the model writes ("Belgeler", "Masaüstü/rapor.pdf",
/// "~/Projeler", "/Volumes/arsiv") into real paths.
///
/// The model's text is split into names here; the storage's own
/// [StorageProvider.joinPath] builds the path, so no separator is assumed.
class AssistantPathResolver {
  AssistantPathResolver(this.context);

  final AssistantContext context;

  /// The home folders people name in Turkish or English, with the folder
  /// names they have on disk (macOS, Linux and Windows differ for videos).
  static const Map<String, List<String>> _homeFolders = {
    'masaüstü': ['Desktop'],
    'desktop': ['Desktop'],
    'belgeler': ['Documents'],
    'dökümanlar': ['Documents'],
    'documents': ['Documents'],
    'indirilenler': ['Downloads'],
    'downloads': ['Downloads'],
    'resimler': ['Pictures'],
    'pictures': ['Pictures'],
    'müzik': ['Music'],
    'music': ['Music'],
    'filmler': ['Movies', 'Videos'],
    'videolar': ['Videos', 'Movies'],
    'movies': ['Movies'],
    'videos': ['Videos'],
  };

  /// Words a model sometimes copies from the sentence into the name
  /// ("eski klasörünü taşı" → "eski klasör").
  static final RegExp _trailingNoun = RegExp(
    r'\s+(klasörü|klasör|dosyası|dosya)$',
    caseSensitive: false,
  );

  /// The existing item [raw] names, or null when there is none.
  Future<ResolvedPath?> existing(String raw) async {
    for (final candidate in _candidates(raw)) {
      final entry = await _stat(candidate.provider, candidate.path);
      if (entry != null) {
        return ResolvedPath(candidate.provider, candidate.path, entry);
      }
    }
    return null;
  }

  /// Where [raw] would be created: its folder must exist, its last name
  /// must not. Null when the folder is missing.
  Future<ResolvedPath?> creatable(String raw) async {
    final names = _names(_clean(raw));
    if (names.isEmpty || names.any((name) => name == '.' || name == '..')) {
      return null;
    }
    final parentText = _rejoin(names.sublist(0, names.length - 1), raw);
    final parent = names.length == 1
        ? ResolvedPath(
            context.active.provider,
            context.active.path,
            await _stat(context.active.provider, context.active.path),
          )
        : await existing(parentText);
    final parentEntry = parent?.entry;
    if (parent == null || parentEntry == null || !parentEntry.isDirectory) {
      return null;
    }
    final path = parent.provider.joinPath(parent.path, names.last);
    return ResolvedPath(
      parent.provider,
      path,
      await _stat(parent.provider, path),
    );
  }

  /// Whether [raw] names a place on another computer ("sftp://…"), which
  /// the assistant does not reach yet.
  static bool isRemoteAddress(String raw) => raw.contains('://');

  Iterable<ResolvedPath> _candidates(String raw) sync* {
    final text = _clean(raw);
    if (text.isEmpty || isRemoteAddress(text)) return;
    yield* _candidatesFor(text);
    final shorter = text.replaceFirst(_trailingNoun, '');
    if (shorter != text && shorter.isNotEmpty) yield* _candidatesFor(shorter);
  }

  Iterable<ResolvedPath> _candidatesFor(String text) sync* {
    final local = context.local;
    final names = _names(text);
    // "." and ".." would let a path climb out of the folder it names.
    if (names.isEmpty || names.any((name) => name == '.' || name == '..')) {
      return;
    }
    if (names.first == '~') {
      yield ResolvedPath(local, _homeJoin(names.skip(1)));
      return;
    }
    // "panel 2", "Panel 1'deki", "2. panel": that panel's folder.
    if (_panelNumber(names.first) case final number?) {
      final panels = context.numbered;
      final panel = number >= 1 && number <= panels.length
          ? panels[number - 1]
          : null;
      if (panel != null) {
        yield ResolvedPath(
          panel.provider,
          _join(panel.provider, panel.path, names.sublist(1)),
        );
      }
      // A folder really named "panel 2" is still found below.
    }
    if (p.isAbsolute(text)) {
      yield ResolvedPath(local, local.normalizePath(text));
      return;
    }
    // Relative to the active panel first, then the other one.
    for (final panel in [context.active, ?context.other]) {
      yield ResolvedPath(
        panel.provider,
        _join(panel.provider, panel.path, names),
      );
    }
    final folders = _homeFolders[_folderKey(names.first)];
    if (folders != null) {
      for (final folder in folders) {
        yield ResolvedPath(local, _homeJoin([folder, ...names.skip(1)]));
      }
    }
  }

  String _homeJoin(Iterable<String> names) =>
      _join(context.local, _home ?? '', names.toList());

  String? _home;

  /// Loads the home folder once; call before resolving.
  Future<void> prepare() async {
    _home ??= await context.local.homePath;
  }

  static String _join(
    StorageProvider provider,
    String base,
    List<String> names,
  ) {
    var path = base;
    for (final name in names) {
      path = provider.joinPath(path, name);
    }
    return provider.normalizePath(path);
  }

  /// The model's text, without the quotes it sometimes keeps.
  static String _clean(String raw) =>
      raw.trim().replaceAll(RegExp(r'''^["'`]+|["'`]+$'''), '').trim();

  /// Names in the model's text. This splits what the model wrote, not a
  /// storage path; both separators are accepted because the model uses
  /// either.
  static List<String> _names(String text) => [
    for (final name in text.split(RegExp(r'[\\/]')))
      if (name.isNotEmpty) name,
  ];

  static String _rejoin(List<String> names, String raw) {
    final text = names.join('/');
    return _clean(raw).startsWith('/') ? '/$text' : text;
  }

  /// The number in "panel 2", "Panel 1'deki", "panel1 de" or "2. panel".
  static int? _panelNumber(String name) {
    final match = RegExp(
      r"^(?:panel\s*(\d+)|(\d+)\.?\s*panel)(?:\s*['’]?\s*\S*)?$",
      caseSensitive: false,
    ).firstMatch(name.trim());
    if (match == null) return null;
    return int.parse(match.group(1) ?? match.group(2)!);
  }

  /// Lower case the Turkish way: "İndirilenler" → "indirilenler".
  static String _folderKey(String name) =>
      name.replaceAll('İ', 'i').toLowerCase();

  static Future<FileEntry?> _stat(StorageProvider provider, String path) async {
    try {
      return await provider.stat(path);
    } on StorageException catch (error) {
      if (error.code == StorageException.notFound) return null;
      rethrow;
    }
  }
}
