import 'package:fir_file_manager/core/ai/ai_backend.dart';
import 'package:fir_file_manager/core/ai/ai_service.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/features/settings/assistant_source_row.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Settings extends Settings {
  _Settings(this._model);
  final AiModelChoice? _model;

  @override
  SettingsState build() => SettingsState(loaded: true, aiModel: _model);

  @override
  Future<void> setAiModel(AiModelChoice? choice) async =>
      state = state.copyWith(aiModel: choice, clearAiModel: choice == null);
}

void main() {
  Future<ProviderContainer> show(
    WidgetTester tester, {
    AiModelChoice? chosen,
    required ServiceModels Function(AiService service) find,
  }) async {
    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(() => _Settings(chosen)),
        serviceModelsProvider.overrideWith(
          (ref, service) async => find(service),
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
          home: Scaffold(body: AssistantSourceRow()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('a local model with tools can be chosen, others cannot', (
    tester,
  ) async {
    final container = await show(
      tester,
      find: (service) => switch (service) {
        AiService.ollama => const ServiceModels([
          ServiceModel(name: 'gemma:2b', canUseTools: false),
          ServiceModel(name: 'big:cloud', runsInCloud: true),
          ServiceModel(name: 'qwen3.5:4b'),
        ]),
        AiService.lmStudio => const ServiceModels([
          ServiceModel(name: 'qwen/qwen3.5-4b', label: 'Qwen3.5 4B'),
        ]),
      },
    );
    expect(find.text('Ollama: 3 model bulundu.'), findsOneWidget);
    AiModelChoice? model() => container.read(settingsProvider).aiModel;

    await tester.tap(find.byKey(const ValueKey('assistant-source-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gemma:2b · Ollama (araç kullanamıyor)').last);
    await tester.pumpAndSettle();
    expect(model(), isNull);
    await tester.tap(find.textContaining('big:cloud').last);
    await tester.pumpAndSettle();
    expect(model(), isNull);

    await tester.tap(find.text('qwen3.5:4b · Ollama').last);
    await tester.pumpAndSettle();
    expect(model(), const AiModelChoice(AiService.ollama, 'qwen3.5:4b'));

    await tester.tap(find.byKey(const ValueKey('assistant-source-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Qwen3.5 4B · LM Studio').last);
    await tester.pumpAndSettle();
    expect(model(), const AiModelChoice(AiService.lmStudio, 'qwen/qwen3.5-4b'));

    await tester.tap(find.byKey(const ValueKey('assistant-source-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uygulamanın kendi modeli').last);
    await tester.pumpAndSettle();
    expect(model(), isNull);
  });

  testWidgets(
    'a closed program keeps the choice, and can be looked for again',
    (tester) async {
      var open = false;
      await show(
        tester,
        chosen: const AiModelChoice(AiService.ollama, 'qwen3.5:4b'),
        find: (service) => open && service == AiService.ollama
            ? const ServiceModels([ServiceModel(name: 'qwen3.5:4b')])
            : const ServiceModels.none(ServiceState.closed),
      );
      expect(find.text('qwen3.5:4b · Ollama'), findsOneWidget);
      expect(find.text('Ollama kapalı ya da kurulu değil.'), findsOneWidget);

      open = true;
      await tester.tap(find.byTooltip('Listeyi yenile'));
      await tester.pumpAndSettle();

      expect(find.text('Ollama: 1 model bulundu.'), findsOneWidget);
    },
  );
}
