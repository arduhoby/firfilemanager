import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test(
    'a child ends when the app is killed',
    () async {
      final dart = p.join(
        Platform.environment['FLUTTER_ROOT']!,
        'bin',
        'cache',
        'dart-sdk',
        'bin',
        'dart.exe',
      );
      final app = await Process.start(dart, [
        p.join('test', 'support', 'child_guard_app.dart'),
      ]);
      final errors = app.stderr.transform(utf8.decoder).join();
      final line = await app.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .firstWhere((_) => true, orElse: () => '');
      if (line.isEmpty) fail('the stand-in app did not start: ${await errors}');
      final [appPid, childPid, tied] = line.split(' ');
      addTearDown(() => Process.killPid(int.parse(childPid)));
      expect(tied, 'true');
      expect(await _isRunning(childPid), isTrue);

      Process.killPid(int.parse(appPid));

      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (await _isRunning(childPid) && DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      expect(await _isRunning(childPid), isFalse);
    },
    skip: Platform.isWindows ? false : 'Job objects exist only on Windows',
  );
}

Future<bool> _isRunning(String pid) async {
  final result = await Process.run('tasklist', [
    '/FI',
    'PID eq $pid',
    '/FO',
    'CSV',
    '/NH',
  ]);
  return '${result.stdout}'.toLowerCase().contains('ping');
}
