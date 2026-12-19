import 'package:fir_file_manager/core/ai/ai_backend.dart';
import 'package:fir_file_manager/core/ai/ollama_backend.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/features/settings/assistant_source_row.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Settings extends Settings {
  _Settings(this._model);
  final String? _model;

  @override
  SettingsState build() => SettingsState(loaded: true, aiOllamaModel: _model);

  @override
  Future<void> setAiOllamaModel(String? name) async => state = state.copyWith(
    aiOllamaModel: name,
    clearAiOllamaModel: name == null,
  );
}

void main() {
  Future<ProviderContainer> show(
    WidgetTester tester, {
    String? chosen,
    required Future<List<OllamaModel>?> Function() find,
  }) async {
    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(() => _Settings(chosen)),
        ollamaModelsProvider.overrideWith((ref) => find()),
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
      find: () async => const [
        OllamaModel(name: 'gemma:2b', canUseTools: false),
        OllamaModel(name: 'big:cloud', runsInCloud: true),
        OllamaModel(name: 'qwen3.5:4b'),
      ],
    );
    expect(find.text("Ollama'da 3 model bulundu."), findsOneWidget);
    String? model() => container.read(settingsProvider).aiOllamaModel;

    await tester.tap(find.byKey(const ValueKey('assistant-source-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gemma:2b (araç kullanamıyor)').last);
    await tester.pumpAndSettle();
    expect(model(), isNull);
    await tester.tap(find.textContaining('big:cloud').last);
    await tester.pumpAndSettle();
    expect(model(), isNull);

    await tester.tap(find.text('qwen3.5:4b').last);
    await tester.pumpAndSettle();
    expect(model(), 'qwen3.5:4b');

    await tester.tap(find.byKey(const ValueKey('assistant-source-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Uygulamanın kendi modeli').last);
    await tester.pumpAndSettle();
    expect(model(), isNull);
  });

  testWidgets('a closed Ollama keeps the choice, and can be looked for again', (
    tester,
  ) async {
    var open = false;
    await show(
      tester,
      chosen: 'qwen3.5:4b',
      find: () async => open ? const [OllamaModel(name: 'qwen3.5:4b')] : null,
    );
    expect(find.text('qwen3.5:4b'), findsOneWidget);
    expect(find.textContaining("Ollama'ya ulaşılamadı"), findsOneWidget);

    open = true;
    await tester.tap(find.byTooltip('Listeyi yenile'));
    await tester.pumpAndSettle();

    expect(find.text("Ollama'da 1 model bulundu."), findsOneWidget);
  });
}
