import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/llama_server.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/theme/app_theme.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_planner.dart';
import 'package:fir_file_manager/features/assistant/assistant_settings.dart';
import 'package:fir_file_manager/features/assistant/assistant_settings_text.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_state.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations_tr.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _ScriptedModel extends LocalModelService {
  _ScriptedModel()
    : super(
        config: () async =>
            const LlamaServerConfig(serverPath: '', modelPath: ''),
      );

  final List<AiReply> replies = [];

  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
    bool thinking = false,
  }) async => replies.removeAt(0);
}

/// Records what the writer set, without a database.
class _RecordingSettings extends Settings {
  final calls = <String>[];

  @override
  SettingsState build() =>
      const SettingsState(loaded: true, menuFontFamily: 'Inter');

  @override
  Future<void> setThemeMode(AppThemeMode mode) async =>
      calls.add('theme ${mode.name}');

  @override
  Future<void> setMenuFont({
    required String? family,
    required double size,
  }) async => calls.add('menu $family $size');

  @override
  Future<void> setDefaultSortAscending(bool ascending) async =>
      calls.add('ascending $ascending');
}

class _RecordingPanels implements AssistantOpenPanels {
  final calls = <String>[];

  @override
  void showHidden(bool show) => calls.add('hidden $show');

  @override
  void sort(String field, {required bool ascending}) =>
      calls.add('sort $field $ascending');
}

void main() {
  const now = SettingsState(
    loaded: true,
    locale: Locale('tr'),
    menuFontSize: 14,
  );

  ParsedSetting parse(String setting, Object? value) =>
      parseAssistantSetting({'setting': setting, 'value': value}, now);

  SettingChange change(String setting, Object? value) =>
      (parse(setting, value) as ValidSetting).change;

  group('setting from the model', () {
    test('dark theme in Turkish or English', () {
      for (final value in ['dark', 'koyu', 'Karanlık']) {
        expect(change('theme', value).value, AppThemeMode.dark);
      }
      expect(change('theme', 'koyu').current, AppThemeMode.system);
    });

    test('switches, sizes, sort and drive buttons', () {
      expect(change('show_hidden', 'evet').value, isTrue);
      expect(change('show_hidden', true).value, isTrue);
      expect(change('menu_font_size', '16').value, 16.0);
      expect(change('sort_by', 'tarih').value, 'date');
      expect(change('sort_ascending', 'azalan').value, isFalse);
      expect(change('drive_display', 'icon_label').value, isNot(isNull));
      expect(change('language', 'İngilizce').value, 'en');
      expect(change('file_part_size_mb', 50).value, 50);
    });

    test('what cannot be used is reported, not guessed', () {
      for (final (setting, value, problem) in [
        ('password', 'x', SettingProblem.unknownSetting),
        ('theme', 'mor', SettingProblem.invalidValue),
        ('menu_font_size', 40, SettingProblem.invalidValue),
        ('file_part_size_mb', 2.5, SettingProblem.invalidValue),
        ('language', 'tr', SettingProblem.unchanged),
        ('menu_font_size', '14', SettingProblem.unchanged),
      ]) {
        expect(
          (parse(setting, value) as InvalidSetting).problem,
          problem,
          reason: '$setting=$value',
        );
      }
    });

    test('the card says what changes in words', () {
      final l10n = AppLocalizationsTr();
      final dark = change('theme', 'dark');
      expect(settingLabel(l10n, dark.setting), 'Tema');
      expect(settingValueText(l10n, dark.setting, dark.current), 'Sistem');
      expect(settingValueText(l10n, dark.setting, dark.value), 'Koyu');
      final size = change('panel_font_size', 16);
      expect(settingValueText(l10n, size.setting, size.value), '16');
    });
  });

  test('a setting changes only after approval', () async {
    final home = Directory.systemTemp.createTempSync('fir-assistant-set-');
    addTearDown(() => home.deleteSync(recursive: true));
    final local = LocalProvider(homePathOverride: home.path);
    final model = _ScriptedModel()
      ..replies.add(
        const AiReply(
          text: '',
          toolCalls: [
            AiToolCall(
              id: 'c',
              name: AssistantTools.changeSetting,
              arguments: {'setting': 'theme', 'value': 'dark'},
            ),
          ],
        ),
      );
    final written = <SettingChange>[];
    final container = ProviderContainer(
      overrides: [
        localModelServiceProvider.overrideWithValue(model),
        assistantContextProvider.overrideWithValue(
          () async => AssistantContext(
            active: AssistantPanel(provider: local, path: home.path),
            local: local,
            settings: now,
          ),
        ),
        assistantRefreshPanelsProvider.overrideWithValue(() async {}),
        assistantSettingsWriterProvider.overrideWithValue(
          (change) async => written.add(change),
        ),
      ],
    );
    addTearDown(container.dispose);
    final controller = container.read(assistantControllerProvider.notifier);

    await controller.send('koyu temaya geç');
    final card =
        container.read(assistantControllerProvider).items.last
            as AssistantProposalItem;
    expect((card.proposal as SettingProposal).change.value, AppThemeMode.dark);
    expect(written, isEmpty);

    await controller.approve(card.id);

    expect(written.single.value, AppThemeMode.dark);
    expect(
      (container.read(assistantControllerProvider).items.last
              as AssistantProposalItem)
          .status,
      ProposalStatus.done,
    );
  });

  test('the writer uses the settings screen\'s own setters', () async {
    final settings = _RecordingSettings();
    final panels = _RecordingPanels();
    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(() => settings),
        assistantOpenPanelsProvider.overrideWithValue(panels),
      ],
    );
    addTearDown(container.dispose);
    final write = container.read(assistantSettingsWriterProvider);

    await write(change('theme', 'dark'));
    await write(change('menu_font_size', 18));
    await write(change('sort_ascending', 'azalan'));

    // The menu font keeps its family; only the size changes.
    expect(settings.calls, [
      'theme dark',
      'menu Inter 18.0',
      'ascending false',
    ]);
    // Asked for now, so the open folders follow at once.
    expect(panels.calls, ['sort name false']);
  });

  test('the open panels show hidden files and sort as asked', () {
    final container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(_RecordingSettings.new)],
    );
    addTearDown(container.dispose);
    final panels = container.read(assistantOpenPanelsProvider);
    TabState tab(PanelId id) =>
        container.read(panelStateProvider(id)).activeTab;

    panels
      ..showHidden(true)
      ..sort('date', ascending: false);

    for (final id in [PanelId.a, PanelId.b]) {
      expect(
        (tab(id).showHidden, tab(id).sortField, tab(id).sortDirection),
        (true, SortField.date, SortDirection.descending),
      );
    }
    panels.showHidden(true);
    expect(
      tab(PanelId.a).showHidden,
      isTrue,
      reason: 'asked twice, not flipped',
    );
  });
}
