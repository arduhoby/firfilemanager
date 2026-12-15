import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider_service.dart';
import 'package:fir_file_manager/features/connections/connection_dialog.dart';
import 'package:fir_file_manager/features/connections/connection_repository.dart';
import 'package:fir_file_manager/features/connections/connections_sidebar.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

Widget _app(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        locale: const Locale('tr'),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    );

class _SeededConnectionRepository extends ConnectionRepository {
  _SeededConnectionRepository(this.profile);

  final ConnectionProfile profile;
  int addCalls = 0;

  @override
  List<ConnectionProfile> build() => [profile];

  @override
  Future<void> addConnection(
    ConnectionProfile connection, {
    String? password,
    String? privateKey,
    String? clientId,
    String? clientSecret,
  }) async {
    addCalls++;
  }

  @override
  Future<String?> getClientId(String id) async => null;

  @override
  Future<String?> getClientSecret(String id) async => null;
}

class _RecordingStorageProviderRegistry extends StorageProviderRegistry {
  int getOrCreateCalls = 0;
  ConnectionProfile? receivedProfile;

  @override
  Map<String, StorageProvider> build() => const {};

  @override
  Future<StorageProvider> getOrCreate(
    ConnectionProfile profile, {
    String? password,
    String? privateKey,
    String? clientId,
    String? clientSecret,
  }) async {
    getOrCreateCalls++;
    receivedProfile = profile;
    return MockStorageProvider(profile: profile);
  }
}

void main() {
  testWidgets('sidebar renders a hierarchical network tree', (tester) async {
    await tester.pumpWidget(_app(const ConnectionsSidebar()));
    await tester.pump();

    expect(find.text('Network'), findsOneWidget);
    expect(find.text('Kayıtlı Bağlantılar'), findsOneWidget);
    expect(find.text('Ağda Bulunanlar'), findsOneWidget);
  });

  testWidgets(
    'network connection form uses protocol defaults and anonymous mode',
    (tester) async {
      await tester.pumpWidget(_app(const ConnectionDialog()));
      await tester.pump();

      expect(find.text('SFTP'), findsOneWidget);
      expect(find.text('Sunucu'), findsOneWidget);
      expect(find.text('Bağlantı ismi (isteğe bağlı)'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Port'))
            .controller!
            .text,
        '22',
      );

      await tester.tap(find.text('FTP'));
      await tester.pump();
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Port'))
            .controller!
            .text,
        '21',
      );

      await tester.ensureVisible(find.byType(Switch));
      await tester.tap(find.byType(Switch));
      await tester.pump();
      expect(find.text('Anonim'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Kullanıcı Adı'))
            .enabled,
        isFalse,
      );
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Şifre'))
            .enabled,
        isFalse,
      );
      expect(find.text('Kaydet'), findsOneWidget);
    },
  );

  testWidgets(
    'cloud connection has only browser-auth explanation and connect action',
    (tester) async {
      await tester.pumpWidget(_app(const ConnectionDialog()));
      await tester.pump();

      await tester.tap(find.text('OneDrive'));
      await tester.pump();

      expect(find.text('Sunucu'), findsNothing);
      expect(
        find.text(
          'Şimdi sizi web sayfasına yönlendireceğim. Gerekli onayları verdikten sonra sayfayı kapatabilirsiniz. Ardından uygulamaya dönüp kullanabilirsiniz.',
        ),
        findsOneWidget,
      );
      expect(find.text('Bağlantı ismi (isteğe bağlı)'), findsNothing);
      expect(find.text('Bağlan'), findsOneWidget);
      expect(find.text('İptal'), findsNothing);
    },
  );

  testWidgets('reuses a saved cloud profile without saving a duplicate', (
    tester,
  ) async {
    final saved = ConnectionProfile(
      id: 'existing-onedrive',
      name: 'OneDrive',
      type: ConnectionType.onedrive,
      authMethod: AuthMethod.oauth2,
    );
    final repository = _SeededConnectionRepository(saved);
    final registry = _RecordingStorageProviderRegistry();
    ConnectionProfile? dialogResult;

    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              dialogResult = await showDialog<ConnectionProfile>(
                context: context,
                builder: (_) => const ConnectionDialog(),
              );
            },
            child: const Text('Aç'),
          ),
        ),
        overrides: [
          connectionRepositoryProvider.overrideWith(() => repository),
          storageProviderRegistryProvider.overrideWith(() => registry),
        ],
      ),
    );
    await tester.tap(find.text('Aç'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OneDrive'));
    await tester.pump();
    await tester.tap(find.text('Bağlan'));
    await tester.pumpAndSettle();

    expect(repository.addCalls, 0);
    expect(registry.getOrCreateCalls, 1);
    expect(registry.receivedProfile, same(saved));
    expect(dialogResult, same(saved));
  });
}
