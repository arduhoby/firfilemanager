import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> arguments) async {
  final config = _ReportConfig.parse(arguments);

  if (config.showHelp) {
    _printUsage();
    return;
  }

  final root = await _repositoryRoot();
  final tests = await _resolveTests(root, config);
  if (tests.isEmpty) {
    stderr.writeln('FAIL: Calistirilacak test dosyasi bulunamadi.');
    exitCode = 2;
    return;
  }

  final coverage = await _CoverageManifest.load(
    root,
    config.coverageManifestPath,
  );
  final report = _FunctionReport(
    startedAt: DateTime.now(),
    coverage: coverage,
  );
  final printer = _TerminalPrinter(stdout);

  printer.printHeader(
    root: root.path,
    mode: config.quick ? 'Hizli kontrol' : 'Tam kontrol',
    testFileCount: tests.length,
  );

  final runner = _FlutterMachineTestRunner(
    root: root,
    config: config,
    printer: printer,
    report: report,
  );

  final exit = await runner.run(tests);
  report.finishedAt = DateTime.now();
  report.runnerExitCode = exit;

  printer.printSummary(report);
  final reports = await _writeDurableReports(
    root: root,
    report: report,
    outputDirectory: config.reportDirectory,
  );
  stdout.writeln('Makine raporu: ${reports.json.path}');
  stdout.writeln('Okunabilir rapor: ${reports.markdown.path}');

  exitCode = report.hasFailure ? 1 : 0;
}

void _printUsage() {
  stdout.writeln('''
Fir File Manager terminal fonksiyon raporu

Kullanim:
  dart tool/function_report.dart
  dart tool/function_report.dart --quick
  dart tool/function_report.dart --all
  dart tool/function_report.dart --fail-fast
  dart tool/function_report.dart --timeout-seconds 300
  dart tool/function_report.dart --report-dir reports/tests
  dart tool/function_report.dart --coverage-manifest tool/operation_coverage.json
  dart tool/function_report.dart --flutter "C:\\path\\to\\flutter.bat"
  dart tool/function_report.dart test/features/settings/settings_dialog_test.dart

Aciklama:
  Varsayilan calisma tum test/**/*_test.dart dosyalarini bulur ve calistirir.
  Her fonksiyon/test terminalde tek tek PASS, FAIL veya SKIP olarak gorunur.
  JSON ve Markdown raporu `build/function-reports/` altina kaydedilir.
  Kapsam manifesti, gercek, simulasyon ve yapilandirilmamis hedefleri ayirir.
''');
}

class _ReportConfig {
  const _ReportConfig({
    required this.quick,
    required this.all,
    required this.failFast,
    required this.showHelp,
    required this.explicitTests,
    required this.flutterExecutable,
    required this.reportDirectory,
    required this.coverageManifestPath,
    required this.timeout,
  });

  final bool quick;
  final bool all;
  final bool failFast;
  final bool showHelp;
  final List<String> explicitTests;
  final String? flutterExecutable;
  final String? reportDirectory;
  final String? coverageManifestPath;
  final Duration timeout;

  static _ReportConfig parse(List<String> arguments) {
    var quick = false;
    var all = false;
    var failFast = false;
    var showHelp = false;
    String? flutterExecutable;
    String? reportDirectory;
    String? coverageManifestPath;
    var timeout = const Duration(minutes: 10);
    final explicitTests = <String>[];

    for (var i = 0; i < arguments.length; i += 1) {
      final argument = arguments[i];
      switch (argument) {
        case '--quick':
          quick = true;
        case '--all':
          all = true;
        case '--fail-fast':
          failFast = true;
        case '--help':
        case '-h':
          showHelp = true;
        case '--flutter':
          if (i + 1 >= arguments.length) {
            throw ArgumentError('--flutter icin yol verilmedi.');
          }
          i += 1;
          flutterExecutable = arguments[i];
        case '--report-dir':
          if (i + 1 >= arguments.length) {
            throw ArgumentError('--report-dir icin yol verilmedi.');
          }
          reportDirectory = arguments[++i];
        case '--coverage-manifest':
          if (i + 1 >= arguments.length) {
            throw ArgumentError('--coverage-manifest icin yol verilmedi.');
          }
          coverageManifestPath = arguments[++i];
        case '--timeout-seconds':
          if (i + 1 >= arguments.length) {
            throw ArgumentError('--timeout-seconds icin deger verilmedi.');
          }
          final seconds = int.tryParse(arguments[++i]);
          if (seconds == null || seconds <= 0) {
            throw ArgumentError('--timeout-seconds pozitif bir tamsayi olmali.');
          }
          timeout = Duration(seconds: seconds);
        default:
          if (argument.startsWith('--')) {
            throw ArgumentError('Bilinmeyen secenek: $argument');
          }
          explicitTests.add(argument);
      }
    }

    if (quick && all) {
      throw ArgumentError('--quick ve --all ayni anda kullanilamaz.');
    }

    return _ReportConfig(
      quick: quick,
      all: all,
      failFast: failFast,
      showHelp: showHelp,
      explicitTests: explicitTests,
      flutterExecutable: flutterExecutable,
      reportDirectory: reportDirectory,
      coverageManifestPath: coverageManifestPath,
      timeout: timeout,
    );
  }
}

Future<Directory> _repositoryRoot() async {
  final result = await Process.run('git', <String>[
    'rev-parse',
    '--show-toplevel',
  ], runInShell: false);

  if (result.exitCode == 0) {
    return Directory(result.stdout.toString().trim());
  }

  return Directory.current;
}

Future<List<String>> _resolveTests(Directory root, _ReportConfig config) async {
  if (config.explicitTests.isNotEmpty) {
    final resolved = config.explicitTests
        .map((path) => _normalizePath(path))
        .toList(growable: false);
    final missing = resolved
        .where((path) => !File(_join(root.path, path)).existsSync())
        .toList(growable: false);
    if (missing.isNotEmpty) {
      throw ArgumentError(
        'Bildirilmis test dosyasi bulunamadi: ${missing.join(', ')}',
      );
    }
    return resolved;
  }

  if (config.quick) {
    return _quickSuite
        .where((path) => File(_join(root.path, path)).existsSync())
        .toList(growable: false);
  }

  return _discoverAllTests(root);
}

Future<List<String>> _discoverAllTests(Directory root) async {
  final testRoot = Directory(_join(root.path, 'test'));
  if (!await testRoot.exists()) {
    return <String>[];
  }

  final files = <String>[];
  await for (final entity in testRoot.list(
    recursive: true,
    followLinks: false,
  )) {
    if (entity is! File || !entity.path.endsWith('_test.dart')) {
      continue;
    }
    files.add(_relativeToRoot(root, entity));
  }
  files.sort();
  return files;
}

const _quickSuite = <String>[
  'test/core/storage/manual_multipart_provider_test.dart',
  'test/core/storage/remote_transfer_failure_test.dart',
  'test/core/storage/webdav_provider_chunking_test.dart',
  'test/features/file_operations/file_operations_service_batch_test.dart',
  'test/features/file_operations/operation_manager/operation_scheduler_test.dart',
  'test/features/settings/settings_dialog_test.dart',
  'test/features/context_menu/command_predicates_test.dart',
  'test/features/shell_adaptive/panel_command_controller_test.dart',
  'test/quality/utf8_source_guard_test.dart',
];

class _FlutterMachineTestRunner {
  _FlutterMachineTestRunner({
    required this.root,
    required this.config,
    required this.printer,
    required this.report,
  });

  final Directory root;
  final _ReportConfig config;
  final _TerminalPrinter printer;
  final _FunctionReport report;

  Future<int> run(List<String> tests) async {
    final executable = _flutterExecutable(config);
    final arguments = <String>[
      'test',
      '--machine',
      if (config.failFast) '--fail-fast',
      ...tests,
    ];

    printer.printRunnerCommand(executable, arguments);

    final process = await Process.start(
      executable,
      arguments,
      workingDirectory: root.path,
      runInShell: Platform.isWindows,
    );

    final stderrBuffer = StringBuffer();

    final stdoutDone = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(_handleMachineLine)
        .asFuture<void>();

    final stderrDone = process.stderr
        .transform(utf8.decoder)
        .listen(stderrBuffer.write)
        .asFuture<void>();

    var timedOut = false;
    final exit = await process.exitCode.timeout(
      config.timeout,
      onTimeout: () {
        timedOut = true;
        process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
    await Future.wait(<Future<void>>[stdoutDone, stderrDone]);

    final standardError = stderrBuffer.toString().trim();
    if (standardError.isNotEmpty) {
      report.runnerMessages.add(standardError);
    }

    if (exit != 0 && report.failed == 0) {
      report.runnerMessages.add(
        'Test calistirici basarisiz bitti fakat tekil FAIL olayi okunamadi. '
        'Cikis kodu: $exit',
      );
    }
    if (timedOut) {
      report.runnerMessages.add(
        'Test calistiricisi ${config.timeout.inSeconds} saniye sonra durduruldu.',
      );
    }

    return exit;
  }

  void _handleMachineLine(String line) {
    if (line.trim().isEmpty) {
      return;
    }

    Map<String, Object?> event;
    try {
      event = _objectMap(jsonDecode(line));
    } catch (_) {
      if (!line.startsWith('[{"event":"test.startedProcess"')) {
        report.runnerMessages.add(line);
      }
      return;
    }

    switch (event['type']) {
      case 'suite':
        final suite = _objectMap(event['suite']);
        final id = suite['id'] as int;
        final path = suite['path']?.toString() ?? suite['url']?.toString();
        if (path != null && path.isNotEmpty) {
          report.suites[id] = _normalizePath(path);
        }
      case 'testStart':
        final test = _objectMap(event['test']);
        final id = test['id'] as int;
        final suiteId = test['suiteID'] as int?;
        final name = test['name']?.toString() ?? 'Isimsiz test';
        final hidden = test['hidden'] == true;
        report.runningTests[id] = _RunningTest(
          id: id,
          suiteId: suiteId,
          name: name,
          hidden: hidden,
        );
      case 'error':
        final testId = event['testID'] as int?;
        final message = event['error']?.toString() ?? 'Bilinmeyen hata';
        final stackTrace = event['stackTrace']?.toString();
        if (testId == null) {
          report.runnerMessages.add(message);
        } else {
          report.errorsByTest
              .putIfAbsent(testId, () => <String>[])
              .add(_compactError(message, stackTrace));
        }
      case 'testDone':
        final testId = event['testID'] as int;
        final result = event['result']?.toString() ?? 'unknown';
        final skipped = event['skipped'] == true || result == 'skipped';
        final running = report.runningTests.remove(testId);
        if (running == null || running.hidden) {
          return;
        }

        final path = running.suiteId == null
            ? 'test'
            : report.suites[running.suiteId!] ?? 'test';
        final category = _categoryFor(path);
        final status = skipped
            ? _ReportStatus.skip
            : result == 'success'
            ? _ReportStatus.pass
            : _ReportStatus.fail;
        if (status == _ReportStatus.pass &&
            running.name.startsWith('loading ')) {
          return;
        }
        final errors = report.errorsByTest.remove(testId) ?? const <String>[];
        final item = _ReportItem(
          status: status,
          category: category,
          filePath: path,
          name: _cleanTestName(running.name),
          details: errors,
        );
        report.items.add(item);
        printer.printItem(item);
    }
  }
}

String _flutterExecutable(_ReportConfig config) {
  if (config.flutterExecutable case final custom?) {
    return custom;
  }

  final flutterBin = Platform.environment['FLUTTER_BIN'];
  if (flutterBin != null && flutterBin.trim().isNotEmpty) {
    return flutterBin;
  }

  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null && flutterRoot.trim().isNotEmpty) {
    return Platform.isWindows
        ? '$flutterRoot\\bin\\flutter.bat'
        : '$flutterRoot/bin/flutter';
  }

  if (Platform.isWindows) {
    const localFlutter = r'C:\Users\melih\flutter-sdk\flutter\bin\flutter.bat';
    if (File(localFlutter).existsSync()) {
      return localFlutter;
    }
    return 'flutter.bat';
  }

  return 'flutter';
}

String _categoryFor(String filePath) {
  final path = _normalizePath(filePath);
  if (path.contains('/settings/')) {
    return 'Ayarlar';
  }
  if (path.contains('/storage/')) {
    return 'Depolama ve uzak baglantilar';
  }
  if (path.contains('/file_operations/')) {
    return 'Dosya islemleri';
  }
  if (path.contains('/context_menu/')) {
    return 'Sag tus menusu';
  }
  if (path.contains('/shell_adaptive/') || path.contains('layout')) {
    return 'Paneller ve komut satiri';
  }
  if (path.contains('/connections/')) {
    return 'Baglantilar';
  }
  if (path.contains('/quality/')) {
    return 'Kod kalite kontrolleri';
  }
  return 'Genel';
}

String _cleanTestName(String name) {
  return name
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll('(setUpAll)', '')
      .trim();
}

String _compactError(String message, String? stackTrace) {
  final lines = <String>[
    ...message.split(RegExp(r'\r?\n')),
    if (stackTrace != null) ...stackTrace.split(RegExp(r'\r?\n')),
  ];
  return lines
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .take(8)
      .join(' | ');
}

class _TerminalPrinter {
  const _TerminalPrinter(this.out);

  final IOSink out;

  void printHeader({
    required String root,
    required String mode,
    required int testFileCount,
  }) {
    out.writeln('');
    out.writeln('Fir File Manager Fonksiyon Raporu');
    out.writeln('Kok klasor : $root');
    out.writeln('Mod        : $mode');
    out.writeln('Test dosyasi: $testFileCount');
    out.writeln('');
  }

  void printRunnerCommand(String executable, List<String> arguments) {
    out.writeln('Calistiriliyor: $executable ${arguments.join(' ')}');
    out.writeln('');
  }

  void printItem(_ReportItem item) {
    final prefix = switch (item.status) {
      _ReportStatus.pass => 'PASS',
      _ReportStatus.fail => 'FAIL',
      _ReportStatus.skip => 'SKIP',
    };

    out.writeln('[$prefix] ${item.category} :: ${item.name}');
    out.writeln('       ${item.filePath}');
    for (final detail in item.details) {
      out.writeln('       Hata: $detail');
    }
  }

  void printSummary(_FunctionReport report) {
    final duration = report.finishedAt?.difference(report.startedAt);
    final byCategory = <String, _CategoryCount>{};
    for (final item in report.items) {
      byCategory
          .putIfAbsent(item.category, _CategoryCount.new)
          .add(item.status);
    }

    out.writeln('');
    out.writeln('Ozet');
    out.writeln('PASS : ${report.passed}');
    out.writeln('FAIL : ${report.failed}');
    out.writeln('SKIP : ${report.skipped}');
    out.writeln('Toplam: ${report.items.length}');
    if (duration != null) {
      out.writeln('Sure : ${duration.inSeconds} sn');
    }
    if (report.runnerExitCode != null) {
      out.writeln('Cikis kodu: ${report.runnerExitCode}');
    }

    if (byCategory.isNotEmpty) {
      out.writeln('');
      out.writeln('Kategori ozeti');
      final categories = byCategory.keys.toList()..sort();
      for (final category in categories) {
        final count = byCategory[category]!;
        out.writeln(
          '- $category: PASS ${count.pass}, FAIL ${count.fail}, '
          'SKIP ${count.skip}',
        );
      }
    }

    if (report.runnerMessages.isNotEmpty) {
      out.writeln('');
      out.writeln('Calistirici mesajlari');
      for (final message in report.runnerMessages) {
        out.writeln('- $message');
      }
    }
  }
}

class _FunctionReport {
  _FunctionReport({required this.startedAt, required this.coverage});

  final DateTime startedAt;
  final _CoverageManifest coverage;
  DateTime? finishedAt;
  int? runnerExitCode;
  final suites = <int, String>{};
  final runningTests = <int, _RunningTest>{};
  final errorsByTest = <int, List<String>>{};
  final items = <_ReportItem>[];
  final runnerMessages = <String>[];

  int get passed =>
      items.where((item) => item.status == _ReportStatus.pass).length;
  int get failed =>
      items.where((item) => item.status == _ReportStatus.fail).length;
  int get skipped =>
      items.where((item) => item.status == _ReportStatus.skip).length;

  bool get hasFailure => failed > 0 || (runnerExitCode ?? 0) != 0;

  Map<String, Object?> toJson() => <String, Object?>{
    'schemaVersion': 1,
    'startedAt': startedAt.toUtc().toIso8601String(),
    'finishedAt': finishedAt?.toUtc().toIso8601String(),
    'durationSeconds': finishedAt?.difference(startedAt).inSeconds,
    'runnerExitCode': runnerExitCode,
    'summary': <String, int>{
      'passed': passed,
      'failed': failed,
      'skipped': skipped,
      'total': items.length,
    },
    'tests': items
        .map(
          (item) => <String, Object?>{
            'status': item.status.name,
            'category': item.category,
            'path': item.filePath,
            'name': item.name,
            'details': item.details,
          },
        )
        .toList(growable: false),
    'runnerMessages': runnerMessages,
    'coverage': coverage.toJson(),
  };
}

class _CoverageManifest {
  const _CoverageManifest({
    required this.path,
    required this.operations,
    required this.targets,
  });

  final String path;
  final List<String> operations;
  final List<_CoverageTarget> targets;

  static Future<_CoverageManifest> load(Directory root, String? requested) async {
    final path = _normalizePath(requested ?? 'tool/operation_coverage.json');
    final file = File(_join(root.path, path));
    if (!await file.exists()) {
      throw ArgumentError('Kapsam manifesti bulunamadi: $path');
    }
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<Object?, Object?>) {
      throw ArgumentError('Kapsam manifesti JSON nesnesi olmali: $path');
    }
    final map = _objectMap(decoded);
    final operations = _stringList(map['operations'], 'operations');
    if (operations.isEmpty || operations.toSet().length != operations.length) {
      throw ArgumentError('Kapsam manifesti benzersiz operasyonlar icermeli.');
    }
    final rawTargets = map['targets'];
    if (rawTargets is! List<Object?> || rawTargets.isEmpty) {
      throw ArgumentError('Kapsam manifestinde en az bir hedef olmali.');
    }
    final targets = rawTargets
        .map((value) => _CoverageTarget.parse(_objectMap(value), operations))
        .toList(growable: false);
    final ids = targets.map((target) => target.id).toSet();
    if (ids.length != targets.length) {
      throw ArgumentError('Kapsam manifestinde hedef kimlikleri benzersiz olmali.');
    }
    for (final target in targets) {
      for (final evidence in target.evidence.values) {
        for (final testPath in evidence.testPaths) {
          if (!File(_join(root.path, testPath)).existsSync()) {
            throw ArgumentError(
              'Kapsam manifestinin bildirdigi test bulunamadi: $testPath '
              '(${target.id})',
            );
          }
        }
      }
    }
    return _CoverageManifest(path: path, operations: operations, targets: targets);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'manifestPath': path,
    'operations': operations,
    'targets': targets.map((target) => target.toJson()).toList(growable: false),
  };
}

class _CoverageTarget {
  const _CoverageTarget({
    required this.id,
    required this.label,
    required this.evidence,
  });

  final String id;
  final String label;
  final Map<String, _CoverageEvidence> evidence;

  static _CoverageTarget parse(Map<String, Object?> map, List<String> operations) {
    final id = map['id']?.toString().trim() ?? '';
    final label = map['label']?.toString().trim() ?? '';
    if (id.isEmpty || label.isEmpty) {
      throw ArgumentError('Her kapsam hedefinin id ve label alani olmali.');
    }
    final rawEvidence = _objectMap(map['operationEvidence']);
    if (rawEvidence.length != operations.length ||
        !operations.every(rawEvidence.containsKey)) {
      throw ArgumentError('$id her operasyon icin kanit bildirmeli.');
    }
    return _CoverageTarget(
      id: id,
      label: label,
      evidence: <String, _CoverageEvidence>{
        for (final operation in operations)
          operation: _CoverageEvidence.parse(
            _objectMap(rawEvidence[operation]),
            targetId: id,
            operation: operation,
          ),
      },
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'label': label,
    'operationEvidence': evidence.map(
      (operation, value) => MapEntry(operation, value.toJson()),
    ),
  };
}

class _CoverageEvidence {
  const _CoverageEvidence({
    required this.level,
    required this.note,
    required this.testPaths,
  });

  static const levels = <String>{
    'real',
    'simulated',
    'manual-configured',
    'unsupported',
    'missing',
  };

  final String level;
  final String note;
  final List<String> testPaths;

  static _CoverageEvidence parse(
    Map<String, Object?> map, {
    required String targetId,
    required String operation,
  }) {
    final level = map['level']?.toString() ?? '';
    final note = map['note']?.toString().trim() ?? '';
    final testPaths = _stringList(map['testPaths'], '$targetId.$operation.testPaths')
        .map(_normalizePath)
        .toList(growable: false);
    if (!levels.contains(level) || note.isEmpty) {
      throw ArgumentError('$targetId/$operation gecersiz kapsam kaniti.');
    }
    if ((level == 'real' || level == 'simulated' || level == 'manual-configured') &&
        testPaths.isEmpty) {
      throw ArgumentError('$targetId/$operation test yolu olmadan $level olamaz.');
    }
    return _CoverageEvidence(level: level, note: note, testPaths: testPaths);
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'level': level,
    'note': note,
    'testPaths': testPaths,
  };
}

List<String> _stringList(Object? value, String field) {
  if (value is! List<Object?> || value.any((item) => item is! String)) {
    throw ArgumentError('$field bir string dizisi olmali.');
  }
  return value.cast<String>();
}

class _WrittenReports {
  const _WrittenReports({required this.json, required this.markdown});

  final File json;
  final File markdown;
}

Future<_WrittenReports> _writeDurableReports({
  required Directory root,
  required _FunctionReport report,
  required String? outputDirectory,
}) async {
  final relativeDirectory = outputDirectory ?? 'build/function-reports';
  final directory = Directory(_join(root.path, _normalizePath(relativeDirectory)));
  await directory.create(recursive: true);
  final stamp = report.startedAt.toUtc().toIso8601String()
      .replaceAll(':', '-')
      .replaceAll('.', '-');
  final jsonFile = File(_join(directory.path, 'function-report-$stamp.json'));
  final markdownFile = File(_join(directory.path, 'function-report-$stamp.md'));
  await jsonFile.writeAsString(
    const JsonEncoder.withIndent('  ').convert(report.toJson()),
  );
  await markdownFile.writeAsString(_reportMarkdown(report));
  return _WrittenReports(json: jsonFile, markdown: markdownFile);
}

String _reportMarkdown(_FunctionReport report) {
  final buffer = StringBuffer()
    ..writeln('# Fir File Manager test report')
    ..writeln()
    ..writeln('- Started: ${report.startedAt.toUtc().toIso8601String()}')
    ..writeln('- Finished: ${report.finishedAt?.toUtc().toIso8601String() ?? 'unknown'}')
    ..writeln('- Result: ${report.hasFailure ? 'FAIL' : 'PASS'}')
    ..writeln('- Tests: ${report.passed} passed, ${report.failed} failed, ${report.skipped} skipped')
    ..writeln()
    ..writeln('## Provider and operation evidence')
    ..writeln()
    ..writeln('| Target | Operation | Evidence | Note |')
    ..writeln('| --- | --- | --- | --- |');
  for (final target in report.coverage.targets) {
    for (final operation in report.coverage.operations) {
      final evidence = target.evidence[operation]!;
      buffer.writeln(
        '| ${target.label} | $operation | ${evidence.level} | ${_markdownCell(evidence.note)} |',
      );
    }
  }
  if (report.runnerMessages.isNotEmpty) {
    buffer
      ..writeln()
      ..writeln('## Runner messages')
      ..writeln();
    for (final message in report.runnerMessages) {
      buffer.writeln('- ${_markdownCell(message)}');
    }
  }
  return buffer.toString();
}

String _markdownCell(String value) =>
    value.replaceAll('|', '\\|').replaceAll(RegExp(r'\s+'), ' ').trim();

class _CategoryCount {
  var pass = 0;
  var fail = 0;
  var skip = 0;

  void add(_ReportStatus status) {
    switch (status) {
      case _ReportStatus.pass:
        pass += 1;
      case _ReportStatus.fail:
        fail += 1;
      case _ReportStatus.skip:
        skip += 1;
    }
  }
}

class _ReportItem {
  const _ReportItem({
    required this.status,
    required this.category,
    required this.filePath,
    required this.name,
    required this.details,
  });

  final _ReportStatus status;
  final String category;
  final String filePath;
  final String name;
  final List<String> details;
}

class _RunningTest {
  const _RunningTest({
    required this.id,
    required this.suiteId,
    required this.name,
    required this.hidden,
  });

  final int id;
  final int? suiteId;
  final String name;
  final bool hidden;
}

enum _ReportStatus { pass, fail, skip }

Map<String, Object?> _objectMap(Object? value) =>
    (value! as Map<Object?, Object?>).map(
      (key, item) => MapEntry(key! as String, item),
    );

String _join(String root, String relative) {
  final normalized = relative.replaceAll('/', Platform.pathSeparator);
  return '$root${Platform.pathSeparator}$normalized';
}

String _normalizePath(String path) => path.replaceAll('\\', '/');

String _relativeToRoot(Directory root, File file) {
  final rootPath = root.absolute.path;
  final filePath = file.absolute.path;
  final prefix = rootPath.endsWith(Platform.pathSeparator)
      ? rootPath
      : '$rootPath${Platform.pathSeparator}';
  if (filePath.startsWith(prefix)) {
    return _normalizePath(filePath.substring(prefix.length));
  }
  return _normalizePath(filePath);
}
