import 'package:fir_file_manager/features/shell_adaptive/file_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The date column is user-resizable, but never narrower than one full
  // date in the panel font: a larger font or a wider system font used to
  // wrap "29.03.2026 13:19" onto two lines.
  test('fits a full date in the panel font', () {
    const style = TextStyle(fontSize: 12);
    final painter = TextPainter(
      text: const TextSpan(text: '29.03.2026 13:19', style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    addTearDown(painter.dispose);

    expect(
      fileDateColumnMinWidth(style, TextScaler.noScaling),
      greaterThanOrEqualTo(painter.width),
    );
  });

  test('grows with the font size and the text scale', () {
    final small = fileDateColumnMinWidth(
      const TextStyle(fontSize: 11),
      TextScaler.noScaling,
    );
    final large = fileDateColumnMinWidth(
      const TextStyle(fontSize: 18),
      TextScaler.noScaling,
    );
    final scaled = fileDateColumnMinWidth(
      const TextStyle(fontSize: 11),
      const TextScaler.linear(1.5),
    );
    expect(large, greaterThan(small));
    expect(scaled, greaterThan(small));
  });
}
