// Stands in for the app in child_process_guard_test.dart: it starts a child,
// ties it to itself, prints both process ids and then waits to be killed.
import 'dart:io';

import 'package:fir_file_manager/core/platform/child_process_guard.dart';

Future<void> main() async {
  final child = await Process.start('ping', ['-n', '120', '127.0.0.1']);
  final tied = endWithThisProcess(child.pid);
  stdout.writeln('$pid ${child.pid} $tied');
  await child.stdout.drain<void>();
}
