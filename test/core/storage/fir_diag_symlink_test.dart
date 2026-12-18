import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('diag: forward-slash relative symlink target after rename', () async {
    final root = await Directory.systemTemp.createTemp('fir-diag-dart-');
    addTearDown(() => root.delete(recursive: true));
    final source = Directory(p.join(root.path, 'source'))..createSync();
    final outside = Directory(p.join(root.path, 'outside'))
      ..createSync();
    final dest = Directory(p.join(root.path, 'destination'))..createSync();
    await File(p.join(outside.path, 'keep.txt')).writeAsString('keep');

    final linkPath = p.join(source.path, 'linked');
    await Link(linkPath).create(p.join('..', 'outside'));
    final st = FileSystemEntity.typeSync(linkPath, followLinks: false);
    final resolved = FileSystemEntity.typeSync(linkPath);
    final target = await Link(linkPath).target();
    // ignore: avoid_print
    print(
      'SOURCE link: type=$st follow=$resolved target=$target '
      'keep=${await File(p.join(linkPath, 'keep.txt')).readAsString()}',
    );

    final tmp = p.join(dest.path, '.linked.fir-diag-partial-link');
    await Link(tmp).create(p.join('..', 'outside'));
    await Link(tmp).rename(p.join(dest.path, 'linked'));
    final destLink = p.join(dest.path, 'linked');
    final destType = FileSystemEntity.typeSync(destLink, followLinks: false);
    final destResolved = FileSystemEntity.typeSync(destLink);
    final destTarget = await Link(destLink).target();
    String readResult;
    try {
      readResult = await File(p.join(destLink, 'keep.txt')).readAsString();
    } catch (e) {
      readResult = 'READ FAILED: $e';
    }
    // ignore: avoid_print
    print(
      'DEST link:  type=$destType follow=$destResolved target=$destTarget '
      'read=$readResult '
      'os=${Platform.operatingSystem}',
    );
    expect(destType, FileSystemEntityType.link);
  });
}
