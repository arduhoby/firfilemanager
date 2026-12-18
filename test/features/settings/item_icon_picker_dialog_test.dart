import 'package:fir_file_manager/core/icons/item_icons.dart';
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/features/settings/item_icon_picker_dialog.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('search, pick an icon and a colour, then save', (tester) async {
    ItemIconPickerResult? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showItemIconPicker(
                  context,
                  itemName: 'raspi_webdav',
                  defaultIcon: ItemIconDefaults.connection(
                    ConnectionType.webdav,
                  ),
                  defaultColor: Colors.blue,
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

    expect(find.text('raspi_webdav'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'yönlendirici');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Bulut'), findsNothing);
    await tester.tap(find.byTooltip('Yönlendirici'));
    await tester.tap(find.byTooltip('Köknar'));
    await tester.pump();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(
      result!.choice,
      const ItemIconChoice(iconId: 'router', colorValue: 0xFF2E6B57),
    );
  });

  testWidgets('reset returns no choice, meaning the default', (tester) async {
    ItemIconPickerResult? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showItemIconPicker(
                  context,
                  itemName: 'OneDrive',
                  defaultIcon: ItemIconDefaults.connection(
                    ConnectionType.onedrive,
                  ),
                  defaultColor: Colors.blue,
                  current: const ItemIconChoice(iconId: 'router'),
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
    await tester.tap(find.text('Varsayılana dön'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.choice, isNull);
  });

  testWidgets('cancel returns nothing and a search miss says so', (
    tester,
  ) async {
    var closed = false;
    ItemIconPickerResult? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showItemIconPicker(
                  context,
                  itemName: 'raspi_webdav',
                  defaultIcon: ItemIconDefaults.home,
                  defaultColor: Colors.blue,
                );
                closed = true;
              },
              child: const Text('aç'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('aç'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'qqqzzz');
    await tester.pumpAndSettle();
    expect(find.text('Eşleşen ikon yok'), findsOneWidget);
    await tester.tap(find.text('İptal'));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, isNull);
  });
}
