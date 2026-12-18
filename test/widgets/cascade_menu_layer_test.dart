import 'package:fir_file_manager/widgets/cascade_menu/cascade_menu_item.dart';
import 'package:fir_file_manager/widgets/cascade_menu/cascade_menu_layer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Regression: a menu taller than the window used to crash the whole app.
///
/// `clamp(8.0, screen.height - menuHeight - 8.0)` throws
/// `ArgumentError: Invalid argument(s): 8.0` as soon as the menu is taller than
/// the screen, which turned the file panel into Flutter's red error screen when
/// the user right-clicked a file in a short window.
void main() {
  List<CascadeMenuItem> buildItems(int count) => <CascadeMenuItem>[
    for (var i = 0; i < count; i++)
      CascadeMenuItem(value: 'item-$i', label: 'Item $i'),
  ];

  Widget harness({
    required Size surface,
    required Offset position,
    List<CascadeMenuItem>? items,
  }) {
    return MediaQuery(
      data: MediaQueryData(size: surface),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: MaterialApp(
          home: Stack(
            children: [
              CascadeMenuLayer(
                items: items ?? buildItems(40),
                position: position,
                onSelect: (_) {},
                onDismissAll: () {},
              ),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('a menu taller than the window opens instead of crashing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      harness(surface: const Size(800, 600), position: const Offset(100, 500)),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Item 0'), findsOneWidget);
  });

  testWidgets('a menu that fits still opens at the requested position', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      harness(
        surface: const Size(1200, 900),
        position: const Offset(300, 200),
        items: buildItems(5),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final box = tester.getTopLeft(find.text('Item 0'));
    expect(box.dx, greaterThan(290));
    expect(box.dy, greaterThan(190));
  });
}
