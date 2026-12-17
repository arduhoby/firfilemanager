import 'package:fir_file_manager/features/shell_adaptive/file_operations_actions.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _show(WidgetTester tester, {VoidCallback? onAsk}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('tr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
              errorSnackBar(context, 'Silme hatası', onAsk: onAsk),
            ),
            child: const Text('show'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('show'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the bar with "Asistana sor" goes away on its own', (
    tester,
  ) async {
    await _show(tester, onAsk: () {});
    expect(find.text('Asistana sor'), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));
    await tester.pumpAndSettle();

    expect(find.text('Silme hatası'), findsNothing);
  });

  testWidgets('the bar can be closed without asking the assistant', (
    tester,
  ) async {
    var asked = false;
    await _show(tester, onAsk: () => asked = true);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(find.text('Silme hatası'), findsNothing);
    expect(asked, isFalse);
  });
}
