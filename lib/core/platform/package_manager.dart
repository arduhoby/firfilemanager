import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../storage/models/transfer_progress.dart';

/// Whether a package is an app with a window or a command-line tool.
enum PackageKind { app, tool }

/// A package as a package manager describes it.
class PackageInfo {
  const PackageInfo({
    required this.id,
    required this.name,
    required this.kind,
    this.description,
    this.version,
    this.homepage,
    this.installed = false,
    this.needsAdmin = false,
  });

  /// What the package manager calls it (`firefox`, `Mozilla.Firefox`).
  final String id;

  /// The name people know it by (`Mozilla Firefox`).
  final String name;
  final PackageKind kind;
  final String? description;
  final String? version;
  final String? homepage;
  final bool installed;

  /// The installer may ask for an administrator password, which an install
  /// started from the app cannot give.
  final bool needsAdmin;

  @override
  String toString() => 'PackageInfo($id, ${kind.name}, $version)';
}

class PackageManagerException implements Exception {
  const PackageManagerException(this.message, {this.exitCode});

  final String message;
  final int? exitCode;

  @override
  String toString() => 'PackageManagerException($exitCode): $message';
}

/// Runs a program (never through a shell) and reports its output lines.
abstract class CommandRunner {
  /// Runs to the end; returns stdout, stderr and the exit code.
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  });

  /// Runs, writes [input] (if any) and closes stdin, calls [onLine] for
  /// each output line and returns the exit code. [cancel] kills the
  /// program.
  Future<int> stream(
    String executable,
    List<String> arguments, {
    required void Function(String line) onLine,
    Map<String, String>? environment,
    CancelToken? cancel,
    String? input,
  });
}

class ProcessCommandRunner implements CommandRunner {
  const ProcessCommandRunner();

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  }) => Process.run(
    executable,
    arguments,
    environment: environment,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );

  @override
  Future<int> stream(
    String executable,
    List<String> arguments, {
    required void Function(String line) onLine,
    Map<String, String>? environment,
    CancelToken? cancel,
    String? input,
  }) async {
    final process = await Process.start(
      executable,
      arguments,
      environment: environment,
    );
    // Nothing else answers a prompt: an installer that asks for a password
    // or a confirmation fails instead of waiting for ever.
    if (input != null) process.stdin.write(input);
    await process.stdin.close();
    final watch = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (cancel?.isCancelled ?? false) process.kill();
    });
    Future<void> lines(Stream<List<int>> output) => output
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .forEach(onLine);
    try {
      await Future.wait([lines(process.stdout), lines(process.stderr)]);
      return await process.exitCode;
    } finally {
      watch.cancel();
    }
  }
}

/// A package id the package managers accept: letters, digits and
/// `@ . _ + - /`, nothing a shell or an option could read differently.
final _packageId = RegExp(r'^[A-Za-z0-9][A-Za-z0-9@._+/-]{0,99}$');

bool isValidPackageId(String id) => _packageId.hasMatch(id);

/// Finds and installs programs with the system's package manager.
abstract class PackageManager {
  String get name;

  /// The command that installs [package], as shown to the user.
  List<String> installCommand(PackageInfo package);

  Future<List<PackageInfo>> search(String query, {int limit = 8});

  /// The package called [id], or null when there is none.
  Future<PackageInfo?> info(String id);

  /// Installs [package]; [onLine] gets the installer's output. Throws
  /// [PackageManagerException] when it fails.
  Future<void> install(
    PackageInfo package, {
    required void Function(String line) onLine,
    CancelToken? cancel,
  });
}

/// Homebrew on macOS: casks are apps, formulae are command-line tools.
class Homebrew implements PackageManager {
  Homebrew(
    this.executable, {
    this.runner = const ProcessCommandRunner(),
    this.applications = '/Applications',
  });

  final String executable;
  final CommandRunner runner;

  /// Where cask apps go; an app already there (from the App Store or a
  /// download) counts as installed, as brew would refuse to replace it.
  final String applications;

  @override
  String get name => 'Homebrew';

  static const _quiet = {
    'HOMEBREW_NO_ENV_HINTS': '1',
    'HOMEBREW_NO_COLOR': '1',
    'HOMEBREW_NO_EMOJI': '1',
  };

  /// Searches and lookups need no fresh package lists.
  static const _readOnly = {..._quiet, 'HOMEBREW_NO_AUTO_UPDATE': '1'};

  @override
  List<String> installCommand(PackageInfo package) => [
    'brew',
    'install',
    if (package.kind == PackageKind.app) '--cask',
    package.id,
  ];

  Future<List<String>> _names(String query, String kind) async {
    final result = await runner.run(executable, [
      'search',
      kind,
      query,
    ], environment: _readOnly);
    if (result.exitCode != 0) return const [];
    return [
      for (final line in (result.stdout as String).split('\n'))
        if (line.trim() case final name
            when name.isNotEmpty &&
                !name.startsWith('==>') &&
                !name.startsWith('Error') &&
                isValidPackageId(name))
          name,
    ];
  }

  @override
  Future<List<PackageInfo>> search(String query, {int limit = 8}) async {
    final text = query.trim();
    if (text.isEmpty) return const [];
    final [casks, formulae] = await Future.wait([
      _names(text, '--cask'),
      _names(text, '--formula'),
    ]);
    int rank(String name) {
      final lower = name.toLowerCase();
      final wanted = text.toLowerCase();
      if (lower == wanted) return 0;
      if (lower.startsWith(wanted)) return 1;
      return 2;
    }

    final ranked = [
      for (final name in casks) (name, PackageKind.app),
      for (final name in formulae) (name, PackageKind.tool),
    ]..sort((a, b) => rank(a.$1).compareTo(rank(b.$1)));
    final chosen = ranked.take(limit).toList();
    final details = await Future.wait([
      _details([
        for (final (name, kind) in chosen)
          if (kind == PackageKind.app) name,
      ], PackageKind.app),
      _details([
        for (final (name, kind) in chosen)
          if (kind == PackageKind.tool) name,
      ], PackageKind.tool),
    ]);
    final byKey = {
      for (final list in details)
        for (final package in list) (package.id, package.kind): package,
    };
    return [for (final (name, kind) in chosen) ?byKey[(name, kind)]];
  }

  @override
  Future<PackageInfo?> info(String id) async {
    if (!isValidPackageId(id)) return null;
    for (final kind in PackageKind.values) {
      final found = await _details([id], kind);
      if (found.isNotEmpty) return found.single;
    }
    return null;
  }

  Future<List<PackageInfo>> _details(List<String> ids, PackageKind kind) async {
    if (ids.isEmpty) return const [];
    final result = await runner.run(executable, [
      'info',
      '--json=v2',
      if (kind == PackageKind.app) '--cask' else '--formula',
      ...ids,
    ], environment: _readOnly);
    if (result.exitCode != 0) return const [];
    final Object? json;
    try {
      json = jsonDecode(result.stdout as String);
    } on FormatException {
      return const [];
    }
    if (json is! Map<String, Object?>) return const [];
    return switch (kind) {
      PackageKind.app => [
        for (final cask in (json['casks'] as List<Object?>? ?? const []))
          if (cask is Map<String, Object?>) _cask(cask),
      ],
      PackageKind.tool => [
        for (final formula in (json['formulae'] as List<Object?>? ?? const []))
          if (formula is Map<String, Object?>) _formula(formula),
      ],
    }.nonNulls.toList();
  }

  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  PackageInfo? _cask(Map<String, Object?> cask) {
    final id = _text(cask['token']);
    if (id == null) return null;
    final names = cask['name'];
    final artifacts = cask['artifacts'];
    final needsAdmin =
        artifacts is List &&
        artifacts.any(
          (artifact) =>
              artifact is Map &&
              (artifact.containsKey('pkg') ||
                  artifact.containsKey('installer')),
        );
    final apps = [
      if (artifacts is List)
        for (final artifact in artifacts)
          if (artifact is Map)
            if (artifact['app'] case final List<Object?> app)
              for (final bundle in app)
                if (bundle is String && bundle.endsWith('.app')) bundle,
    ];
    final present = apps.any(
      (bundle) => Directory('$applications/$bundle').existsSync(),
    );
    return PackageInfo(
      id: id,
      name: names is List && names.isNotEmpty && names.first is String
          ? names.first as String
          : id,
      kind: PackageKind.app,
      description: _text(cask['desc']),
      version: _text(cask['version']),
      homepage: _text(cask['homepage']),
      installed: cask['installed'] != null || present,
      needsAdmin: needsAdmin,
    );
  }

  static PackageInfo? _formula(Map<String, Object?> formula) {
    final id = _text(formula['full_name']) ?? _text(formula['name']);
    if (id == null) return null;
    final versions = formula['versions'];
    final installed = formula['installed'];
    return PackageInfo(
      id: id,
      name: _text(formula['name']) ?? id,
      kind: PackageKind.tool,
      description: _text(formula['desc']),
      version: versions is Map ? _text(versions['stable']) : null,
      homepage: _text(formula['homepage']),
      installed: installed is List && installed.isNotEmpty,
    );
  }

  @override
  Future<void> install(
    PackageInfo package, {
    required void Function(String line) onLine,
    CancelToken? cancel,
  }) async {
    if (!isValidPackageId(package.id)) {
      throw PackageManagerException('Invalid package id: ${package.id}');
    }
    final command = installCommand(package);
    final exitCode = await runner.stream(
      executable,
      command.sublist(1),
      environment: _quiet,
      onLine: onLine,
      cancel: cancel,
    );
    if (cancel?.isCancelled ?? false) {
      throw PackageManagerException('Cancelled', exitCode: exitCode);
    }
    if (exitCode != 0) {
      throw PackageManagerException(
        'brew install exited with $exitCode',
        exitCode: exitCode,
      );
    }
  }
}

/// winget on Windows. Its output is a table whose headers follow the
/// system language, so columns are found by position, not by name.
class Winget implements PackageManager {
  Winget({
    this.executable = 'winget',
    this.runner = const ProcessCommandRunner(),
  });

  final String executable;
  final CommandRunner runner;

  @override
  String get name => 'winget';

  static const _agree = [
    '--accept-source-agreements',
    '--disable-interactivity',
  ];

  @override
  List<String> installCommand(PackageInfo package) => [
    'winget',
    'install',
    '--id',
    package.id,
    '--exact',
    '--silent',
    '--accept-package-agreements',
    ..._agree,
  ];

  /// Rows of a winget table: name, id, version.
  static List<(String, String, String?)> parseTable(String output) {
    final lines = const LineSplitter()
        .convert(output)
        .map((line) => line.replaceAll('\r', ''))
        .toList();
    final rule = lines.indexWhere((line) => RegExp(r'^-{10,}').hasMatch(line));
    if (rule < 1) return const [];
    final header = lines[rule - 1];
    final starts = [
      for (final match in RegExp(r'\S+').allMatches(header)) match.start,
    ];
    if (starts.length < 3) return const [];
    String column(String line, int index) {
      final start = starts[index];
      if (start >= line.length) return '';
      final end = index + 1 < starts.length
          ? starts[index + 1].clamp(start, line.length)
          : line.length;
      return line.substring(start, end).trim();
    }

    return [
      for (final line in lines.skip(rule + 1))
        if (line.trim().isNotEmpty && line.length > starts[1])
          (column(line, 0), column(line, 1), _orNull(column(line, 2))),
    ];
  }

  static String? _orNull(String text) => text.isEmpty ? null : text;

  @override
  Future<List<PackageInfo>> search(String query, {int limit = 8}) async {
    final text = query.trim();
    if (text.isEmpty) return const [];
    final result = await runner.run(executable, [
      'search',
      '--query',
      text,
      ..._agree,
    ]);
    if (result.exitCode != 0) return const [];
    return [
      for (final (name, id, version) in parseTable(result.stdout as String))
        if (isValidPackageId(id))
          PackageInfo(
            id: id,
            name: name,
            kind: PackageKind.app,
            version: version,
          ),
    ].take(limit).toList();
  }

  @override
  Future<PackageInfo?> info(String id) async {
    if (!isValidPackageId(id)) return null;
    final result = await runner.run(executable, [
      'search',
      '--id',
      id,
      '--exact',
      ..._agree,
    ]);
    if (result.exitCode != 0) return null;
    final rows = parseTable(result.stdout as String);
    final row = rows.where((row) => row.$2 == id).firstOrNull;
    if (row == null) return null;
    final installed = await runner.run(executable, [
      'list',
      '--id',
      id,
      '--exact',
      ..._agree,
    ]);
    return PackageInfo(
      id: id,
      name: row.$1,
      kind: PackageKind.app,
      version: row.$3,
      installed:
          installed.exitCode == 0 && (installed.stdout as String).contains(id),
    );
  }

  @override
  Future<void> install(
    PackageInfo package, {
    required void Function(String line) onLine,
    CancelToken? cancel,
  }) async {
    if (!isValidPackageId(package.id)) {
      throw PackageManagerException('Invalid package id: ${package.id}');
    }
    final exitCode = await runner.stream(
      executable,
      installCommand(package).sublist(1),
      onLine: onLine,
      cancel: cancel,
    );
    if (cancel?.isCancelled ?? false) {
      throw PackageManagerException('Cancelled', exitCode: exitCode);
    }
    if (exitCode != 0) {
      throw PackageManagerException(
        'winget install exited with $exitCode',
        exitCode: exitCode,
      );
    }
  }
}

/// The package manager of this computer, or null when it has none the app
/// knows (Homebrew on macOS, winget on Windows).
Future<PackageManager?> findPackageManager({
  CommandRunner runner = const ProcessCommandRunner(),
}) async {
  if (Platform.isMacOS) {
    for (final path in ['/opt/homebrew/bin/brew', '/usr/local/bin/brew']) {
      if (File(path).existsSync()) return Homebrew(path, runner: runner);
    }
    return null;
  }
  if (Platform.isWindows) {
    try {
      final result = await runner.run('where', ['winget']);
      if (result.exitCode == 0) return Winget(runner: runner);
    } on ProcessException {
      return null;
    }
  }
  return null;
}
