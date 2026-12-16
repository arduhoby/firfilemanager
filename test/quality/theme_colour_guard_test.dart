// The shell, the progress panel and the tab bar take every colour from the
// theme (ColorScheme + FirColors), so the fir palette and dark mode reach
// them. A literal colour such as `Colors.orange` or `Color(0x…)` in these
// files fails here; `Colors.transparent` is allowed.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _themedFiles = <String>[
  'lib/features/shell_adaptive/dual_pane_shell.dart',
  'lib/features/shell_adaptive/panel_tabs_bar.dart',
  'lib/features/shell_adaptive/widgets/floating_operation_mini_box.dart',
  'lib/features/shell_adaptive/widgets/operation_progress_panel.dart',
];

final _literalColour = RegExp(r'\bColors\.(?!transparent\b)\w+|Color\(0x');

void main() {
  test('themed shell files use theme colours only', () {
    final offenders = <String>[];
    for (final path in _themedFiles) {
      final lines = File(path).readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (_literalColour.hasMatch(lines[i])) {
          offenders.add('$path:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(
      offenders,
      isEmpty,
      reason: 'Use Theme.of(context).colorScheme or FirColors.of(theme).',
    );
  });
}
