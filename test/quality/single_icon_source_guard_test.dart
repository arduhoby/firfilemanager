// Drive and connection icons come from one place: lib/core/icons/item_icons.dart.
//
// Five widgets used to map a connection type to an icon on their own, and they
// disagreed (Google Drive was one icon in the drive bar and another in the
// sidebar), so a user's custom icon could not show the same everywhere. A new
// `ConnectionType.x => Icons.y` mapping outside the shared source fails here.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

const _iconSource = 'lib/core/icons/item_icons.dart';

final _typeToIcon = RegExp(
  r'ConnectionType\.\w+(\s*\|\|\s*ConnectionType\.\w+)*\s*=>\s*Icons\.',
);

void main() {
  test('connection-type icons are mapped only in the shared icon source', () {
    final offenders = <String>[];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = p.posix.joinAll(p.split(entity.path));
      if (path == _iconSource || path.endsWith('.g.dart')) continue;
      final count = _typeToIcon.allMatches(entity.readAsStringSync()).length;
      if (count > 0) offenders.add('$path ($count)');
    }
    expect(
      offenders,
      isEmpty,
      reason: 'Use ItemIconDefaults / resolveItemIcon from $_iconSource.',
    );
  });
}
