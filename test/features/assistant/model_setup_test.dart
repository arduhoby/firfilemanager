import 'dart:async';
import 'dart:io';

import 'package:fir_file_manager/core/ai/model_download.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/theme/app_theme.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_model_offer.dart';
import 'package:fir_file_manager/features/assistant/model_setup_controller.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// Settings kept in memory.
class _MemorySettings extends Settings {
  _MemorySettings(this.initial);

  final SettingsState initial;

  @override
  SettingsState build() => initial;

  @override
  Future<void> setAssistantEnabled(bool value) async =>
      state = state.copyWith(assistantEnabled: value);

  @override
  Future<void> setAiOfferAnswered() async =>
      state = state.copyWith(aiOfferAnswered: true);

  @override
  Future<void> setAiModelFolder(String? path) async => state = path == null
      ? state.copyWith(clearAiModelFolder: true)
      : state.copyWith(aiModelFolder: path);

  @override
  Future<void> setAiModelPath(String? path) async => state = path == null
      ? state.copyWith(clearAiModelPath: true)
      : state.copyWith(aiModelPath: path);
}

/// Writes the model at once, or fails as a test asks; can be held open.
class _FakeDownloader extends ModelDownloader {
  int calls = 0;
  ModelDownloadFailure? failWith;
  Completer<void>? hold;

  @override
  Future<File> download(
    ModelSource source,
    Directory folder, {
    void Function(int received, int total)? onProgress,
    CancelToken? cancel,
  }) async {
    calls++;
    onProgress?.call(source.size ~/ 2, source.size);
    final gate = hold;
    if (gate != null) {
      cancel?.onCancel(() {
        if (!gate.isCompleted) gate.complete();
      });
      await gate.future;
    }
    if (cancel?.isCancelled ?? false) {
      throw const ModelDownloadException(
        ModelDownloadFailure.cancelled,
        'cancelled',
      );
    }
    final failure = failWith;
    if (failure != null) throw ModelDownloadException(failure, 'test');
    folder.createSync(recursive: true);
    return File('${folder.path}/${source.fileName}')..writeAsStringSync('m');
  }
}

void main() {
  late Directory folder;
  late _FakeDownloader downloader;

  final source = ModelSource(
    url: Uri.parse('http://127.0.0.1/model'),
    fileName: 'model.gguf',
    size: 2740937888,
    sha256: '0' * 64,
  );

  setUp(() {
    folder = Directory.systemTemp.createTempSync('fir-model-setup-');
    downloader = _FakeDownloader();
  });

  tearDown(() => folder.deleteSync(recursive: true));

  List<Override> overrides(SettingsState settings) => [
    settingsProvider.overrideWith(() => _MemorySettings(settings)),
    modelSetupEnvironmentProvider.overrideWithValue(
      ModelSetupEnvironment(
        source: source,
        folder: (chosen) async => chosen == null ? folder : Directory(chosen),
        resolveModel: (configured, chosen) async =>
            configured ?? '${chosen ?? folder.path}/${source.fileName}',
        downloader: downloader,
      ),
    ),
  ];

  Future<ProviderContainer> containerWith(SettingsState settings) async {
    final container = ProviderContainer(overrides: overrides(settings));
    addTearDown(container.dispose);
    container.listen(modelSetupProvider, (_, _) {});
    await pumpEventQueue();
    return container;
  }

  group('model setup', () {
    test('the model is missing until it is downloaded', () async {
      final container = await containerWith(const SettingsState(loaded: true));
      expect(container.read(modelSetupProvider).phase, ModelSetupPhase.missing);

      await container.read(modelSetupProvider.notifier).download();

      expect(container.read(modelSetupProvider).phase, ModelSetupPhase.ready);
      expect(File('${folder.path}/model.gguf').existsSync(), isTrue);
    });

    test('a model file already here is ready without a download', () async {
      File('${folder.path}/model.gguf').writeAsStringSync('m');
      final container = await containerWith(const SettingsState(loaded: true));

      expect(container.read(modelSetupProvider).phase, ModelSetupPhase.ready);
      expect(downloader.calls, 0);
    });

    test('a downloaded model replaces a missing chosen file', () async {
      final container = await containerWith(
        SettingsState(loaded: true, aiModelPath: '${folder.path}/gone.gguf'),
      );
      expect(container.read(modelSetupProvider).phase, ModelSetupPhase.missing);

      await container.read(modelSetupProvider.notifier).download();
      await pumpEventQueue();

      expect(container.read(settingsProvider).aiModelPath, isNull);
      expect(container.read(modelSetupProvider).phase, ModelSetupPhase.ready);
    });

    test(
      'the model goes to the chosen folder and is looked for there',
      () async {
        final chosen = Directory('${folder.path}/arsiv')..createSync();
        final container = await containerWith(
          SettingsState(loaded: true, aiModelFolder: chosen.path),
        );

        await container.read(modelSetupProvider.notifier).download();

        expect(File('${chosen.path}/model.gguf').existsSync(), isTrue);
        expect(File('${folder.path}/model.gguf').existsSync(), isFalse);

        // Back to the app's folder, where there is no model.
        await container.read(settingsProvider.notifier).setAiModelFolder(null);
        await pumpEventQueue();
        expect(
          container.read(modelSetupProvider).phase,
          ModelSetupPhase.missing,
        );
      },
    );

    test('stopping a download leaves the model missing', () async {
      downloader.hold = Completer<void>();
      final container = await containerWith(const SettingsState(loaded: true));
      final running = container.read(modelSetupProvider.notifier).download();
      await pumpEventQueue();
      final during = container.read(modelSetupProvider);
      expect(during.phase, ModelSetupPhase.downloading);
      expect(during.fraction, closeTo(0.5, 0.01));

      container.read(modelSetupProvider.notifier).cancel();
      await running;

      expect(container.read(modelSetupProvider).phase, ModelSetupPhase.missing);
    });

    test('a damaged download is reported', () async {
      downloader.failWith = ModelDownloadFailure.integrity;
      final container = await containerWith(const SettingsState(loaded: true));

      await container.read(modelSetupProvider.notifier).download();

      final state = container.read(modelSetupProvider);
      expect(state.phase, ModelSetupPhase.failed);
      expect(state.failure, ModelDownloadFailure.integrity);
    });
  });

  group('first start question', () {
    Future<ProviderContainer> pumpOffer(
      WidgetTester tester,
      SettingsState settings, {
      bool supported = true,
    }) async {
      final container = ProviderContainer(overrides: overrides(settings));
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AppTheme.light,
            locale: const Locale('tr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AssistantModelOffer(
              supported: supported,
              child: const Scaffold(body: Text('panels')),
            ),
          ),
        ),
      );
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('declining keeps the app without the assistant', (
      tester,
    ) async {
      final container = await pumpOffer(
        tester,
        const SettingsState(loaded: true),
      );
      expect(find.text('Yerel asistan'), findsOneWidget);
      expect(find.textContaining('2.6 GB'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('assistant-offer-skip')));
      await tester.pumpAndSettle();

      final settings = container.read(settingsProvider);
      expect(settings.aiOfferAnswered, isTrue);
      expect(settings.assistantEnabled, isFalse);
      expect(downloader.calls, 0);
      expect(find.text('Yerel asistan'), findsNothing);
    });

    testWidgets('accepting turns the assistant on and downloads the model', (
      tester,
    ) async {
      final container = await pumpOffer(
        tester,
        const SettingsState(loaded: true),
      );

      await tester.tap(find.byKey(const ValueKey('assistant-offer-download')));
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();

      final settings = container.read(settingsProvider);
      expect(settings.aiOfferAnswered, isTrue);
      expect(settings.assistantEnabled, isTrue);
      expect(container.read(assistantControllerProvider).open, isTrue);
      expect(downloader.calls, 1);
      expect(container.read(modelSetupProvider).phase, ModelSetupPhase.ready);
    });

    testWidgets('the question is asked only once', (tester) async {
      await pumpOffer(
        tester,
        const SettingsState(loaded: true, aiOfferAnswered: true),
      );

      expect(find.text('Yerel asistan'), findsNothing);
    });

    testWidgets('a model the installer brought switches the assistant on', (
      tester,
    ) async {
      File('${folder.path}/model.gguf').writeAsStringSync('m');

      final container = await pumpOffer(
        tester,
        const SettingsState(loaded: true),
      );

      expect(find.text('Yerel asistan'), findsNothing);
      expect(container.read(settingsProvider).assistantEnabled, isTrue);
      expect(container.read(settingsProvider).aiOfferAnswered, isTrue);
    });

    testWidgets('platforms without the model are never asked', (tester) async {
      final container = await pumpOffer(
        tester,
        const SettingsState(loaded: true),
        supported: false,
      );

      expect(find.text('Yerel asistan'), findsNothing);
      expect(container.read(settingsProvider).aiOfferAnswered, isFalse);
    });
  });
}
