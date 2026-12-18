import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The panel's key handler runs before the focused text field sees a key, so it
/// must step aside while a panel text input has focus. This is the shape of
/// that bug: Space was consumed by the panel instead of typing a space.
void main() {
  testWidgets('panel ignores Space while its text field has focus', (
    tester,
  ) async {
    final panelFocus = FocusNode(debugLabel: 'panel');
    final fieldFocus = FocusNode(debugLabel: 'field');
    final controller = TextEditingController();
    var panelSpaceHits = 0;
    var panelIsTextInputFocused = false;
    addTearDown(() {
      panelFocus.dispose();
      fieldFocus.dispose();
      controller.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Focus(
            focusNode: panelFocus,
            onKeyEvent: (node, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              if (panelIsTextInputFocused) return KeyEventResult.ignored;
              if (event.logicalKey == LogicalKeyboardKey.space) {
                panelSpaceHits++;
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (!panelFocus.hasFocus) panelFocus.requestFocus();
              },
              child: Column(
                children: [
                  const Expanded(child: SizedBox.expand()),
                  Padding(
                    padding: const EdgeInsets.all(8),
                    child: TextField(
                      controller: controller,
                      focusNode: fieldFocus,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();

    final primary = FocusManager.instance.primaryFocus?.context;
    panelIsTextInputFocused =
        primary?.findAncestorWidgetOfExactType<EditableText>() != null;
    expect(panelIsTextInputFocused, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    expect(panelSpaceHits, 0, reason: 'the panel must not consume Space');
  });

  testWidgets('panel still handles Space when no text field has focus', (
    tester,
  ) async {
    final panelFocus = FocusNode(debugLabel: 'panel');
    var panelSpaceHits = 0;
    var panelIsTextInputFocused = false;
    addTearDown(panelFocus.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Focus(
            focusNode: panelFocus,
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event is! KeyDownEvent) return KeyEventResult.ignored;
              if (panelIsTextInputFocused) return KeyEventResult.ignored;
              if (event.logicalKey == LogicalKeyboardKey.space) {
                panelSpaceHits++;
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final primary = FocusManager.instance.primaryFocus?.context;
    panelIsTextInputFocused =
        primary?.findAncestorWidgetOfExactType<EditableText>() != null;
    expect(panelIsTextInputFocused, isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();

    expect(panelSpaceHits, 1);
  });
}
