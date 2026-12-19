import 'package:fir_file_manager/core/ai/ai_backend.dart';
import 'package:fir_file_manager/core/ai/ai_service.dart';
import 'package:fir_file_manager/core/ai/custom_service.dart';
import 'package:fir_file_manager/core/ai/custom_service_store.dart';
import 'package:fir_file_manager/core/platform/ai_program_locator.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/features/assistant/model_setup_controller.dart';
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

class _Setup extends ModelSetupController {
  _Setup(this._phase);
  final ModelSetupPhase _phase;

  @override
  ModelSetupState build() => ModelSetupState(phase: _phase);
}

class _Programs extends AiProgramLocator {
  _Programs({this.installed = const {}, this.onOpen});
  final Set<AiService> installed;
  final bool Function()? onOpen;

  @override
  String? locate(AiService service) =>
      installed.contains(service) ? '/${service.label}' : null;

  @override
  Future<bool> open(String path) async => onOpen!();
}

class _NoServices extends CustomServices {
  @override
  Future<List<CustomService>> build() async => const [];
}

void main() {
  Future<ProviderContainer> show(
    WidgetTester tester, {
    AiModelChoice? chosen,
    bool own = true,
    AiProgramLocator? programs,
    required ServiceModels Function(AiService service) find,
  }) async {
    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(() => _Settings(chosen)),
        customServicesProvider.overrideWith(_NoServices.new),
        modelSetupProvider.overrideWith(
          () => _Setup(own ? ModelSetupPhase.ready : ModelSetupPhase.missing),
        ),
        aiProgramLocatorProvider.overrideWithValue(programs ?? _Programs()),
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

  testWidgets('a model with tools can be chosen, others cannot', (
    tester,
  ) async {
    final container = await show(
      tester,
      find: (service) => switch (service) {
        AiService.ollama => const ServiceModels([
          ServiceModel(name: 'gemma:2b', canUseTools: false),
          ServiceModel(name: 'qwen3.5:4b'),
        ]),
        AiService.lmStudio => const ServiceModels([
          ServiceModel(name: 'qwen/qwen3.5-4b', label: 'Qwen3.5 4B'),
        ]),
        _ => throw StateError('$service is not a program to look for'),
      },
    );
    expect(find.text('Ollama: 2 model bulundu.'), findsOneWidget);
    AiModelChoice? model() => container.read(settingsProvider).aiModel;

    await tester.tap(find.byKey(const ValueKey('assistant-source-model')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gemma:2b · Ollama (araç kullanamıyor)').last);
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

  const closed = ServiceModels.none(ServiceState.closed);

  testWidgets('without any model the three ways are explained', (tester) async {
    await show(tester, own: false, find: (_) => closed);
    expect(find.text('Model seçilmedi'), findsOneWidget);
    expect(find.textContaining('Üç yoldan biri yeter'), findsOneWidget);
    expect(find.text('Aç'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('assistant-source-model')));
    await tester.pumpAndSettle();
    expect(find.text('Uygulamanın kendi modeli'), findsNothing);
  });

  testWidgets('a closed program is told from a missing one', (tester) async {
    await show(
      tester,
      programs: _Programs(installed: {AiService.ollama, AiService.lmStudio}),
      find: (_) => closed,
    );
    expect(find.text('Ollama kurulu ama kapalı.'), findsOneWidget);
    expect(
      find.textContaining('LM Studio kurulu ama sunucusu kapalı'),
      findsOneWidget,
    );
    // Only Ollama is ready once it is open.
    expect(find.text('Aç'), findsOneWidget);
    expect(find.textContaining('Üç yoldan'), findsNothing);
  });

  testWidgets('Ollama is opened only by the button', (tester) async {
    var opened = 0;
    var asked = 0;
    await show(
      tester,
      programs: _Programs(
        installed: {AiService.ollama},
        onOpen: () {
          opened++;
          return true;
        },
      ),
      find: (service) {
        if (service != AiService.ollama) return closed;
        // It needs a moment after it was opened.
        if (opened == 0 || ++asked < 3) return closed;
        return const ServiceModels([ServiceModel(name: 'qwen3.5:4b')]);
      },
    );
    expect(opened, 0);

    await tester.tap(find.text('Aç'));
    await tester.pump();
    expect(find.text('Ollama açılıyor…'), findsOneWidget);
    expect(find.text('Aç'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 1));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.pumpAndSettle();

    expect(opened, 1);
    expect(asked, 3);
    expect(find.text('Ollama: 1 model bulundu.'), findsOneWidget);
  });

  testWidgets('an Ollama that cannot be opened is said so', (tester) async {
    await show(
      tester,
      programs: _Programs(installed: {AiService.ollama}, onOpen: () => false),
      find: (_) => closed,
    );
    await tester.tap(find.text('Aç'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ollama cevap vermedi'), findsOneWidget);
    expect(find.text('Aç'), findsOneWidget);
  });
}
