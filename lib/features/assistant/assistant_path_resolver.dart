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

  /// Up to three existing paths whose names are close to the last name in
  /// [raw]: in the folder [raw] names when that exists, else in the panels
  /// and the home folder. Paths under home are shown with "~".
  Future<List<String>> similar(String raw) async {
    final names = _names(_clean(raw).replaceFirst(_trailingNoun, ''));
    if (names.isEmpty) return const [];
    final wanted = _fold(names.last);
    if (wanted.isEmpty) return const [];
    final places = <(StorageProvider, String)>[];
    if (names.length > 1) {
      final parent = await existing(
        _rejoin(names.sublist(0, names.length - 1), raw),
      );
      if (parent != null && (parent.entry?.isDirectory ?? false)) {
        places.add((parent.provider, parent.path));
      }
    }
    if (places.isEmpty) {
      for (final panel in [context.active, ?context.other]) {
        places.add((panel.provider, panel.path));
      }
      if (_home case final home?) places.add((context.local, home));
    }
    final found = <(int, String)>[];
    final seen = <String>{};
    for (final (provider, folder) in places) {
      final List<FileEntry> entries;
      try {
        entries = await provider.list(folder);
      } on StorageException {
        continue;
      }
      for (final entry in entries) {
        final score = _closeness(wanted, _fold(entry.name));
        if (score == null || !seen.add(entry.path)) continue;
        found.add((score, _shown(provider, entry.path)));
      }
    }
    found.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final (_, path) in found.take(3)) path];
  }

  /// How far [name] is from [wanted]; null when it is not close. Equal
  /// apart from case and Turkish letters is 0, one inside the other 1,
  /// a typo or two 2 or 3.
  static int? _closeness(String wanted, String name) {
    if (name == wanted) return 0;
    if (wanted.length >= 3 &&
        (name.contains(wanted) || wanted.contains(name) && name.length >= 3)) {
      return 1;
    }
    if (wanted.length < 4) return null;
    final distance = _distance(wanted, name, limit: 2);
    return distance == null ? null : 1 + distance;
  }

  /// Edit distance, or null when it is above [limit].
  static int? _distance(String a, String b, {required int limit}) {
    if ((a.length - b.length).abs() > limit) return null;
    var previous = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final current = List<int>.filled(b.length + 1, 0)..[0] = i;
      var best = current[0];
      for (var j = 1; j <= b.length; j++) {
        final cost = a[i - 1] == b[j - 1] ? 0 : 1;
        current[j] = [
          previous[j] + 1,
          current[j - 1] + 1,
          previous[j - 1] + cost,
        ].reduce((x, y) => x < y ? x : y);
        if (current[j] < best) best = current[j];
      }
      if (best > limit) return null;
      previous = current;
    }
    return previous[b.length] <= limit ? previous[b.length] : null;
  }

  /// Lower case without Turkish letters, for comparing names.
  static String _fold(String name) => _folderKey(name)
      .replaceAll('ı', 'i')
      .replaceAll('ş', 's')
      .replaceAll('ğ', 'g')
      .replaceAll('ü', 'u')
      .replaceAll('ö', 'o')
      .replaceAll('ç', 'c');

  String _shown(StorageProvider provider, String path) {
    final home = _home;
    if (identical(provider, context.local) &&
        home != null &&
        path.startsWith(home) &&
        path.length > home.length &&
        (path[home.length] == '/' || path[home.length] == r'\')) {
      return '~${path.substring(home.length)}';
    }
    return path;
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
    // "." alone is the folder the active panel shows.
    if (text == '.' || text == './') {
      yield ResolvedPath(context.active.provider, context.active.path);
      return;
    }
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
