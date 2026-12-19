import 'package:fir_file_manager/core/ai/ai_backend.dart';
import 'package:fir_file_manager/core/ai/ai_permissions.dart';
import 'package:fir_file_manager/core/ai/ai_service.dart';
import 'package:fir_file_manager/core/ai/custom_service.dart';
import 'package:fir_file_manager/core/ai/custom_service_store.dart';
import 'package:fir_file_manager/core/ai/internet_backend.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/features/settings/ai_permissions_section.dart';
import 'package:fir_file_manager/features/settings/assistant_source_row.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Settings extends Settings {
  @override
  SettingsState build() => const SettingsState(loaded: true);

  @override
  Future<void> setAiModel(AiModelChoice? choice) async =>
      state = state.copyWith(aiModel: choice, clearAiModel: choice == null);
}

final _claude = CustomService(
  id: 'a',
  name: 'Claude',
  address: Uri.parse('https://api.anthropic.com/v1'),
  model: 'claude-opus-5-5',
);

class _Services extends CustomServices {
  @override
  Future<List<CustomService>> build() async => [_claude];
}

/// The permissions without the database.
class _Permissions extends AiPermissions {
  @override
  Future<Map<String, AiPermission>> build() async => const {};

  @override
  Future<void> allowData(String scope, String label) async =>
      state = AsyncData({...state.value!, scope: AiPermission(label: label)});

  @override
  Future<void> setActions(String scope, {required bool allowed}) async =>
      state = AsyncData({
        ...state.value!,
        scope: AiPermission(
          label: state.value![scope]!.label,
          actions: allowed,
        ),
      });

  @override
  Future<void> forget(String scope) async =>
      state = AsyncData({...state.value!}..remove(scope));
}

void main() {
  late ProviderContainer container;
  final scope = permissionScope(_claude);
  AiModelChoice? model() => container.read(settingsProvider).aiModel;
  AiPermissions permissions() => container.read(aiPermissionsProvider.notifier);

  Future<void> show(WidgetTester tester) async {
    container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(_Settings.new),
        customServicesProvider.overrideWith(_Services.new),
        aiPermissionsProvider.overrideWith(_Permissions.new),
        serviceModelsProvider.overrideWith(
          (ref, service) async => service == AiService.ollama
              ? const ServiceModels([
                  ServiceModel(name: 'big:cloud', runsInCloud: true),
                ])
              : const ServiceModels.none(ServiceState.closed),
        ),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [AssistantSourceRow(), AiPermissionsSection()],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String name) async {
    await tester.tap(find.byKey(const ValueKey('assistant-source-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(name).last);
    await tester.pumpAndSettle();
  }

  testWidgets('a service is chosen only after its data permission', (
    tester,
  ) async {
    await show(tester);
    await choose(tester, 'Claude · claude-opus-5-5');
    expect(find.text('Claude hizmetine veri gönderilsin mi?'), findsOneWidget);
    expect(find.textContaining('api.anthropic.com'), findsOneWidget);
    await tester.tap(find.text('İptal'));
    await tester.pumpAndSettle();
    expect(model(), isNull);
    expect(permissions().allowsData(scope), isFalse);

    await choose(tester, 'Claude · claude-opus-5-5');
    await tester.tap(find.text('İzin ver'));
    await tester.pumpAndSettle();
    expect(model(), const AiModelChoice(AiService.internet, 'a'));
    expect(permissions().allowsData(scope), isTrue);
    expect(permissions().allowsActions(scope), isFalse);
  });

  testWidgets("Ollama's cloud models ask as well", (tester) async {
    await show(tester);
    await choose(tester, 'big:cloud');
    expect(find.textContaining('ollama.com'), findsOneWidget);
    await tester.tap(find.text('İzin ver'));
    await tester.pumpAndSettle();
    expect(model(), const AiModelChoice(AiService.ollamaCloud, 'big:cloud'));
  });

  testWidgets('both permissions can be given and taken back', (tester) async {
    await show(tester);
    await choose(tester, 'Claude · claude-opus-5-5');
    await tester.tap(find.text('İzin ver'));
    await tester.pumpAndSettle();
    final data = find.byKey(ValueKey('ai-data-$scope'));
    final actions = find.byKey(ValueKey('ai-actions-$scope'));

    await tester.tap(actions);
    await tester.pumpAndSettle();
    expect(permissions().allowsActions(scope), isTrue);
    await tester.tap(actions);
    await tester.pumpAndSettle();
    expect(permissions().allowsActions(scope), isFalse);

    await tester.tap(data);
    await tester.pumpAndSettle();
    expect(permissions().allowsData(scope), isFalse);
    expect(tester.widget<SwitchListTile>(actions).onChanged, isNull);

    // Giving it again shows what is sent, like the first time.
    await tester.tap(data);
    await tester.pumpAndSettle();
    await tester.tap(find.text('İzin ver'));
    await tester.pumpAndSettle();
    expect(permissions().allowsData(scope), isTrue);
  });
}
