import 'dart:convert';
import 'dart:io';

import '../storage/models/transfer_progress.dart';
import 'package_manager.dart';

/// One thing `mo clean` would clean, such as "Chrome cache".
class CleanItem {
  const CleanItem({required this.section, required this.label, this.detail});

  final String section;
  final String label;

  /// What Mole says about it ("12 items, 1.19GB"), without "dry".
  final String? detail;

  /// The size in [detail], when it names one.
  int? get bytes => parseMoleSize(detail);
}

/// What `mo clean --dry-run` found.
class CleanPreview {
  const CleanPreview({
    required this.items,
    this.potential,
    this.systemSkipped = false,
  });

  final List<CleanItem> items;

  /// Mole's own total ("6.36GB").
  final String? potential;

  /// System caches were left out: they need an administrator password.
  final bool systemSkipped;
}

/// An app `mo uninstall` can remove.
class MoleApp {
  const MoleApp({
    required this.name,
    required this.uninstallName,
    required this.path,
    this.size,
    this.source,
  });

  final String name;

  /// The exact name `mo uninstall` accepts.
  final String uninstallName;
  final String path;
  final String? size;

  /// Where it came from: `Homebrew` or `App`.
  final String? source;
}

/// What `mo uninstall --dry-run` would remove.
class UninstallPreview {
  const UninstallPreview({required this.app, required this.files, this.total});

  final MoleApp app;

  /// The app and its leftovers, each with its size as Mole shows it.
  final List<(String path, String? size)> files;
  final String? total;
}

class MoleException implements Exception {
  const MoleException(this.message, {this.lines = const []});

  final String message;

  /// Mole's last output lines.
  final List<String> lines;

  @override
  String toString() => 'MoleException: $message';
}

final _ansi = RegExp(r'\x1B\[[0-?]*[ -/]*[@-~]');

String stripAnsi(String text) => text.replaceAll(_ansi, '');

/// Bytes in a size such as `1.19GB` or `62KB` (Mole counts in 1024s).
int? parseMoleSize(String? text) {
  if (text == null) return null;
  final match = RegExp(r'(\d+(?:\.\d+)?)\s*(B|KB|MB|GB|TB)\b').firstMatch(text);
  if (match == null) return null;
  final value = double.parse(match.group(1)!);
  const units = {'B': 0, 'KB': 1, 'MB': 2, 'GB': 3, 'TB': 4};
  var bytes = value;
  for (var i = 0; i < units[match.group(2)]!; i++) {
    bytes *= 1024;
  }
  return bytes.round();
}

/// Reads the output of `mo clean --dry-run`.
CleanPreview parseCleanPreview(String output) {
  final items = <CleanItem>[];
  var section = '';
  String? potential;
  var systemSkipped = false;
  for (final raw in const LineSplitter().convert(stripAnsi(output))) {
    final line = raw.trim();
    if (line.startsWith('➤ ')) {
      section = line.substring(2).trim();
    } else if (line.startsWith('→ ')) {
      final text = line.substring(2).trim();
      final split = text.indexOf(' · ');
      final label = split < 0 ? text : text.substring(0, split).trim();
      var detail = split < 0 ? null : text.substring(split + 3).trim();
      if (detail != null) {
        detail = detail.replaceAll(RegExp(r'\s+dry$'), '').trim();
        if (detail.isEmpty) detail = null;
      }
      items.add(CleanItem(section: section, label: label, detail: detail));
    } else if (line.startsWith('Potential space:')) {
      potential = RegExp(
        r'Potential space:\s*([^|]+)',
      ).firstMatch(line)?.group(1)?.trim();
    } else if (line.contains('need sudo') || line.contains('requires sudo')) {
      systemSkipped = true;
    }
  }
  return CleanPreview(
    items: items,
    potential: potential,
    systemSkipped: systemSkipped,
  );
}

/// Reads the output of `mo uninstall --list` (a JSON array).
List<MoleApp> parseMoleApps(String output) {
  final start = output.indexOf('[');
  if (start < 0) return const [];
  final Object? json;
  try {
    json = jsonDecode(output.substring(start));
  } on FormatException {
    return const [];
  }
  if (json is! List) return const [];
  return [
    for (final app in json)
      if (app is Map &&
          app['name'] is String &&
          app['uninstall_name'] is String &&
          app['path'] is String)
        MoleApp(
          name: app['name'] as String,
          uninstallName: app['uninstall_name'] as String,
          path: app['path'] as String,
          size: app['size'] is String ? app['size'] as String : null,
          source: app['source'] is String ? app['source'] as String : null,
        ),
  ];
}

/// Reads the output of `mo uninstall --dry-run <name>`.
UninstallPreview parseUninstallPreview(MoleApp app, String output) {
  final files = <(String, String?)>[];
  String? total;
  var listing = false;
  for (final raw in const LineSplitter().convert(stripAnsi(output))) {
    final line = raw.trim();
    if (line.startsWith('Files to be removed')) {
      listing = true;
    } else if (listing && line.startsWith('✓ ')) {
      final text = line.substring(2).trim();
      final split = text.lastIndexOf(' , ');
      files.add(
        split < 0
            ? (text, null)
            : (text.substring(0, split).trim(), text.substring(split + 3)),
      );
    } else if (line.startsWith('Would remove')) {
      total = RegExp(r'would free ([^:]+)').firstMatch(line)?.group(1)?.trim();
    }
  }
  return UninstallPreview(app: app, files: files, total: total);
}

/// Mole (https://mole.fit), which cleans caches and removes apps with
/// their leftovers. The app runs it without a terminal: it then skips
/// what needs an administrator password, and moves what it removes to the
/// Trash.
class Mole {
  Mole(this.executable, {this.runner = const ProcessCommandRunner()});

  final String executable;
  final CommandRunner runner;

  /// A plain environment: an app started from the Dock has a short PATH,
  /// and Mole calls brew and other tools by name.
  Map<String, String> get _environment => {
    'PATH': [
      File(executable).parent.path,
      '/opt/homebrew/bin',
      '/usr/local/bin',
      '/usr/bin',
      '/bin',
      '/usr/sbin',
      '/sbin',
    ].join(':'),
    'HOME': Platform.environment['HOME'] ?? '',
    'TERM': 'dumb',
    'NO_COLOR': '1',
    // Never remove for good: what Mole removes can be put back from the
    // Trash.
    'MOLE_DELETE_MODE': 'trash',
  };

  Future<(int, List<String>)> _collect(
    List<String> arguments, {
    String? input,
    CancelToken? cancel,
    void Function(String line)? onLine,
  }) async {
    final lines = <String>[];
    final code = await runner.stream(
      executable,
      arguments,
      environment: _environment,
      input: input,
      cancel: cancel,
      onLine: (line) {
        final text = stripAnsi(line);
        lines.add(text);
        onLine?.call(text);
      },
    );
    return (code, lines);
  }

  /// Lists what `mo clean` would clean; changes nothing.
  Future<CleanPreview> previewClean({
    CancelToken? cancel,
    void Function(String line)? onLine,
  }) async {
    final (code, lines) = await _collect(
      const ['clean', '--dry-run'],
      cancel: cancel,
      onLine: onLine,
    );
    if (cancel?.isCancelled ?? false) {
      throw const MoleException('Cancelled');
    }
    if (code != 0) {
      throw MoleException('mo clean --dry-run exited with $code', lines: lines);
    }
    return parseCleanPreview(lines.join('\n'));
  }

  /// Cleans what [previewClean] listed, moving it to the Trash.
  Future<void> clean({
    required void Function(String line) onLine,
    CancelToken? cancel,
  }) async {
    final (code, lines) = await _collect(
      const ['clean'],
      cancel: cancel,
      onLine: onLine,
    );
    if (code != 0) {
      throw MoleException('mo clean exited with $code', lines: lines);
    }
  }

  Future<List<MoleApp>> apps() async {
    final result = await runner.run(executable, const [
      'uninstall',
      '--list',
    ], environment: _environment);
    if (result.exitCode != 0) return const [];
    return parseMoleApps(result.stdout as String);
  }

  /// Lists what removing [app] would remove; changes nothing. Mole asks
  /// "Proceed?" even for a preview; the answer is given here.
  Future<UninstallPreview> previewUninstall(MoleApp app) async {
    final (code, lines) = await _collect([
      'uninstall',
      '--dry-run',
      app.uninstallName,
    ], input: 'y\n');
    if (code != 0) {
      throw MoleException(
        'mo uninstall --dry-run exited with $code',
        lines: lines,
      );
    }
    return parseUninstallPreview(app, lines.join('\n'));
  }

  /// Removes [app] and its leftovers to the Trash. The user approved this
  /// in the app, which answers Mole's own questions.
  Future<void> uninstall(
    MoleApp app, {
    required void Function(String line) onLine,
  }) async {
    final (code, lines) = await _collect(
      ['uninstall', app.uninstallName],
      input: 'y\n\n',
      onLine: onLine,
    );
    if (code != 0) {
      throw MoleException('mo uninstall exited with $code', lines: lines);
    }
  }
}

/// Mole on this computer, or null when it is not installed. Only macOS:
/// the Windows Mole has not been tried with the app yet.
Mole? findMole({CommandRunner runner = const ProcessCommandRunner()}) {
  if (!Platform.isMacOS) return null;
  for (final path in ['/opt/homebrew/bin/mo', '/usr/local/bin/mo']) {
    if (File(path).existsSync()) return Mole(path, runner: runner);
  }
  return null;
}
