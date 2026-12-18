// Pressing Copy in the destination dialog put a red error screen on the
// window: the dialog's text controller was disposed as soon as the dialog
// returned, while its closing animation still rebuilt the text field (the
// progress panel appearing at that moment triggers such a rebuild).
import 'package:fir_file_manager/features/shell_adaptive/widgets/transfer_destination_dialog.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the dialog survives a rebuild while it closes', (tester) async {
    final scale = ValueNotifier<double>(1);
    addTearDown(scale.dispose);
    String? result;
    await tester.pumpWidget(
      ValueListenableBuilder<double>(
        valueListenable: scale,
        builder: (context, value, _) => MaterialApp(
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(value)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showTransferDestinationDialog(
                    context,
                    title: 'Kopyala (1 items)',
                    buttonLabel: 'Kopyala',
                    initialDestPath: '/hedef',
                  );
                  // What the shell does next: the app rebuilds while the
                  // dialog is still animating out.
                  scale.value = 1.01;
                },
                child: const Text('aç'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Kopyala'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(result, '/hedef');
    expect(find.byType(AlertDialog), findsNothing);
  });
}
