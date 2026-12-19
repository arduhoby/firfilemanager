import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/theme/app_theme.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_model_offer.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
}

void main() {
  group('first start question', () {
    Future<ProviderContainer> pumpOffer(
      WidgetTester tester,
      SettingsState settings, {
      bool supported = true,
    }) async {
      final container = ProviderContainer(
        overrides: [
          settingsProvider.overrideWith(() => _MemorySettings(settings)),
        ],
      );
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
      expect(find.text('Asistan'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('assistant-offer-skip')));
      await tester.pumpAndSettle();

      final settings = container.read(settingsProvider);
      expect(settings.aiOfferAnswered, isTrue);
      expect(settings.assistantEnabled, isFalse);
      expect(find.text('Asistan'), findsNothing);
    });

    testWidgets('accepting opens the assistant', (tester) async {
      final container = await pumpOffer(
        tester,
        const SettingsState(loaded: true),
      );

      await tester.tap(find.byKey(const ValueKey('assistant-offer-open')));
      await tester.runAsync(pumpEventQueue);
      await tester.pumpAndSettle();

      final settings = container.read(settingsProvider);
      expect(settings.aiOfferAnswered, isTrue);
      expect(settings.assistantEnabled, isTrue);
      expect(container.read(assistantControllerProvider).open, isTrue);
    });

    testWidgets('the question is asked only once', (tester) async {
      await pumpOffer(
        tester,
        const SettingsState(loaded: true, aiOfferAnswered: true),
      );

      expect(find.text('Asistan'), findsNothing);
    });

    testWidgets('an assistant switched on before is not asked about', (
      tester,
    ) async {
      final container = await pumpOffer(
        tester,
        const SettingsState(loaded: true, assistantEnabled: true),
      );

      expect(find.text('Asistan'), findsNothing);
      expect(container.read(settingsProvider).assistantEnabled, isTrue);
      expect(container.read(settingsProvider).aiOfferAnswered, isTrue);
    });

    testWidgets('platforms without the assistant are never asked', (
      tester,
    ) async {
      final container = await pumpOffer(
        tester,
        const SettingsState(loaded: true),
        supported: false,
      );

      expect(find.text('Asistan'), findsNothing);
      expect(container.read(settingsProvider).aiOfferAnswered, isFalse);
    });
  });
}
