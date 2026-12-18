import 'package:fir_file_manager/features/settings/font_picker_dialog.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const families = ['Avenir', 'Courier New', 'Menlo', 'Times New Roman'];

  Future<FontPickerResult?> Function() harness(
    WidgetTester tester, {
    String? current,
    String? inheritLabel,
  }) {
    FontPickerResult? result;
    return () async {
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  result = await showFontPicker(
                    context,
                    title: 'Panel yazı tipi',
                    families: Future.value(families),
                    current: current,
                    defaultLabel: inheritLabel ?? 'Sistem yazı tipi',
                  );
                },
                child: const Text('aç'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('aç'));
      await tester.pumpAndSettle();
      return result;
    };
  }

  testWidgets('search narrows the list and each name is drawn in its font', (
    tester,
  ) async {
    await harness(tester)();
    expect(find.text('Panel yazı tipi'), findsOneWidget);
    expect(find.text('Menlo'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'new');
    await tester.pumpAndSettle();
    expect(find.text('Menlo'), findsNothing);
    expect(find.text('Courier New'), findsOneWidget);
    expect(find.text('Times New Roman'), findsOneWidget);

    final sample = tester.widget<Text>(find.text('Courier New'));
    expect(sample.style?.fontFamily, 'Courier New');
  });

  testWidgets('picking a family returns it', (tester) async {
    FontPickerResult? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showFontPicker(
                  context,
                  title: 'Menü yazı tipi',
                  families: Future.value(families),
                  defaultLabel: 'Sistem yazı tipi',
                );
              },
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Avenir'));
    await tester.pumpAndSettle();
    expect(result?.family, 'Avenir');
  });

  testWidgets('the default entry returns no family', (tester) async {
    FontPickerResult? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showFontPicker(
                  context,
                  title: 'Panel yazı tipi',
                  families: Future.value(families),
                  current: 'Menlo',
                  defaultLabel: 'Menü yazı tipiyle aynı',
                );
              },
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Menü yazı tipiyle aynı'));
    await tester.pumpAndSettle();
    expect(result, isNotNull);
    expect(result!.family, isNull);
  });

  testWidgets('an empty font list says so and still offers the default', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showFontPicker(
                context,
                title: 'Menü yazı tipi',
                families: Future.value(const <String>[]),
                defaultLabel: 'Sistem yazı tipi',
              ),
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    expect(find.text('Sistem yazı tipi'), findsOneWidget);
    expect(find.text('Yüklü yazı tipleri okunamadı'), findsOneWidget);
  });
}
