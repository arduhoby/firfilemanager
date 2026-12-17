import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The local provider runs on the UI isolate. On a slow disk (a FAT USB stick
/// mounted through FSKit) one `mkdir` or `lstat` can take long, and a sync
/// call holds the UI thread for all of it: a copy to USB froze the window
/// while it created the target folders. The calls a copy, a listing and a
/// folder scan make for every item must stay async.
void main() {
  final source = File(
    'lib/core/storage/providers/local_provider.dart',
  ).readAsStringSync();

  String body(String signature) {
    final start = source.indexOf(signature);
    expect(start, isNonNegative, reason: '$signature not found');
    final end = source.indexOf('\n  }\n', start);
    return source.substring(start, end);
  }

  for (final signature in [
    'Future<void> mkdir(',
    'Future<bool> exists(',
    'Future<FileEntry> stat(',
    'Future<FileEntry> _pathToFileEntry(',
  ]) {
    test('$signature makes no sync file system call', () {
      expect(body(signature), isNot(contains('Sync(')));
    });
  }

  test('no directory is created with a sync call', () {
    expect(source, isNot(contains('createSync(')));
  });
}
