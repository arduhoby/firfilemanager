import 'package:fir_file_manager/features/settings/settings_dialog.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  testWidgets('shows the installed application version in settings', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          packageInfoProvider.overrideWith(
            (ref) async => PackageInfo(
              appName: 'Fir File Manager',
              packageName: 'fir_file_manager',
              version: '1.0.3',
              buildNumber: '3',
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SettingsDialog()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Sürüm'), findsOneWidget);
    expect(find.text('1.0.3 (3)'), findsOneWidget);
  });

  testWidgets('shows compact panel and drive appearance controls', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SettingsDialog()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Paneller ve sürücüler'), findsOneWidget);
    expect(find.text('Aktif panel rengi'), findsOneWidget);
    expect(find.byKey(const ValueKey('drive-display-mode')), findsOneWidget);
    expect(find.byType(Slider), findsWidgets);
    expect(find.byType(Scrollbar), findsOneWidget);
  });

  testWidgets('opens cloud service API credentials from settings', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SettingsDialog()),
        ),
      ),
    );
    await tester.pump();

    final apiKeysTile = find.widgetWithText(ListTile, 'API anahtarları');
    expect(apiKeysTile, findsOneWidget);
    await tester.ensureVisible(apiKeysTile);
    await tester.tap(apiKeysTile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Bulut Servisleri API Anahtarları'), findsOneWidget);
  });

  testWidgets('API credentials do not expose OneDrive configuration', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SettingsDialog()),
        ),
      ),
    );
    await tester.pump();

    final apiKeysTile = find.widgetWithText(ListTile, 'API anahtarları');
    await tester.ensureVisible(apiKeysTile);
    await tester.tap(apiKeysTile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('OneDrive', skipOffstage: false), findsNothing);
    expect(
      find.byKey(const ValueKey('onedrive-client-id'), skipOffstage: false),
      findsNothing,
    );
    expect(
      find.text('Google Drive ve Dropbox OAuth bilgileri'),
      findsOneWidget,
    );
  });
}
