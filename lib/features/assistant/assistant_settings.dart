import 'dart:ui' show Locale;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/settings_provider.dart';
import '../../core/theme/app_fonts.dart';
import '../../core/theme/app_theme.dart';
import '../file_operations/file_operations_state.dart';

/// The settings the assistant may change. Nothing here touches files,
/// connections or passwords, and every change can be set back.
enum AssistantSetting {
  theme,
  language,
  singlePanel,
  showHidden,
  verifyCopies,
  animationSounds,
  menuFontSize,
  panelFontSize,
  sortBy,
  sortAscending,
  driveDisplay,
  filePartSizeMb,
}

/// The tool's name for each setting.
const assistantSettingNames = {
  AssistantSetting.theme: 'theme',
  AssistantSetting.language: 'language',
  AssistantSetting.singlePanel: 'single_panel',
  AssistantSetting.showHidden: 'show_hidden',
  AssistantSetting.verifyCopies: 'verify_copies',
  AssistantSetting.animationSounds: 'animation_sounds',
  AssistantSetting.menuFontSize: 'menu_font_size',
  AssistantSetting.panelFontSize: 'panel_font_size',
  AssistantSetting.sortBy: 'sort_by',
  AssistantSetting.sortAscending: 'sort_ascending',
  AssistantSetting.driveDisplay: 'drive_display',
  AssistantSetting.filePartSizeMb: 'file_part_size_mb',
};

/// One setting, from what it is now to what it will be.
class SettingChange {
  const SettingChange(this.setting, this.value, this.current);

  final AssistantSetting setting;

  /// An [AppThemeMode], a language code, a bool, a number, a sort field
  /// name or a [DriveDisplayMode].
  final Object value;
  final Object current;

  @override
  String toString() => 'SettingChange(${setting.name}: $current -> $value)';
}

sealed class ParsedSetting {
  const ParsedSetting();
}

class ValidSetting extends ParsedSetting {
  const ValidSetting(this.change);

  final SettingChange change;
}

enum SettingProblem {
  /// Not a setting the assistant can change.
  unknownSetting,

  /// A value the setting cannot take.
  invalidValue,

  /// The setting already has this value.
  unchanged,
}

class InvalidSetting extends ParsedSetting {
  const InvalidSetting(this.problem, [this.detail = '']);

  final SettingProblem problem;
  final String detail;
}

String _fold(String text) => text
    .toLowerCase()
    .replaceAll('ı', 'i')
    .replaceAll('İ', 'i')
    .replaceAll('ş', 's')
    .replaceAll('ğ', 'g')
    .replaceAll('ü', 'u')
    .replaceAll('ö', 'o')
    .replaceAll('ç', 'c')
    .replaceAll(RegExp('[^a-z0-9.]'), '');

bool? _bool(Object? value) {
  if (value is bool) return value;
  if (value is! String) return null;
  return switch (_fold(value)) {
    'true' || 'on' || 'yes' || 'acik' || 'ac' || 'evet' || 'goster' => true,
    'false' ||
    'off' ||
    'no' ||
    'kapali' ||
    'kapat' ||
    'hayir' ||
    'gizle' => false,
    _ => null,
  };
}

double? _number(Object? value) => switch (value) {
  final num number => number.toDouble(),
  final String text => double.tryParse(text.trim().replaceAll(',', '.')),
  _ => null,
};

AssistantSetting? _settingFromName(String name) {
  final folded = _fold(name).replaceAll('.', '');
  for (final MapEntry(:key, :value) in assistantSettingNames.entries) {
    if (_fold(value).replaceAll('.', '') == folded) return key;
  }
  return null;
}

/// Reads `change_setting`'s `setting` and `value` against [current].
ParsedSetting parseAssistantSetting(
  Map<String, Object?> arguments,
  SettingsState current,
) {
  final name = arguments['setting'];
  final setting = name is String ? _settingFromName(name) : null;
  if (setting == null) {
    return InvalidSetting(SettingProblem.unknownSetting, '$name');
  }
  final raw = arguments['value'];
  final text = raw is String ? _fold(raw) : '';

  final (Object? value, Object now) = switch (setting) {
    AssistantSetting.theme => (
      switch (text) {
        'dark' || 'koyu' || 'karanlik' || 'gece' => AppThemeMode.dark,
        'light' || 'acik' || 'aydinlik' || 'gunduz' => AppThemeMode.light,
        'system' || 'sistem' || 'otomatik' || 'auto' => AppThemeMode.system,
        _ => null,
      },
      current.themeMode,
    ),
    AssistantSetting.language => (
      switch (text) {
        'tr' || 'turkce' || 'turkish' => 'tr',
        'en' || 'ingilizce' || 'english' => 'en',
        _ => null,
      },
      current.locale?.languageCode ?? '',
    ),
    AssistantSetting.singlePanel => (_bool(raw), current.singlePanelMode),
    AssistantSetting.showHidden => (_bool(raw), current.showHiddenByDefault),
    AssistantSetting.verifyCopies => (_bool(raw), current.verifyCopies),
    AssistantSetting.animationSounds => (
      _bool(raw),
      current.playAnimationSounds,
    ),
    AssistantSetting.menuFontSize => (_fontSize(raw), current.menuFontSize),
    AssistantSetting.panelFontSize => (_fontSize(raw), current.panelFontSize),
    AssistantSetting.sortBy => (
      switch (text) {
        'name' || 'ad' || 'isim' => 'name',
        'date' || 'tarih' => 'date',
        'size' || 'boyut' => 'size',
        'type' || 'tur' || 'uzanti' => 'type',
        _ => null,
      },
      current.defaultSortFieldName,
    ),
    AssistantSetting.sortAscending => (
      switch (text) {
        'artan' || 'ascending' || 'asc' => true,
        'azalan' || 'descending' || 'desc' => false,
        _ => _bool(raw),
      },
      current.defaultSortAscending,
    ),
    AssistantSetting.driveDisplay => (
      switch (text) {
        'icon' ||
        'simge' ||
        'icononly' ||
        'yalnizsimge' => DriveDisplayMode.iconOnly,
        'label' ||
        'ad' ||
        'yazi' ||
        'labelonly' ||
        'yalnizad' => DriveDisplayMode.labelOnly,
        'iconlabel' ||
        'iconandlabel' ||
        'simgeveyazi' ||
        'simgevead' ||
        'ikisi' => DriveDisplayMode.iconAndLabel,
        _ => null,
      },
      current.driveDisplayMode,
    ),
    AssistantSetting.filePartSizeMb => (
      switch (_number(raw)) {
        final size?
            when size >= 1 && size <= 99 && size == size.roundToDouble() =>
          size.round(),
        _ => null,
      },
      current.filePartSizeMb,
    ),
  };
  if (value == null) {
    return InvalidSetting(SettingProblem.invalidValue, '$raw');
  }
  if (value == now) {
    return InvalidSetting(SettingProblem.unchanged, '$raw');
  }
  return ValidSetting(SettingChange(setting, value, now));
}

double? _fontSize(Object? raw) => switch (_number(raw)) {
  final size? when size >= AppFonts.minSize && size <= AppFonts.maxSize => size,
  _ => null,
};

/// The panels on screen. The settings for hidden files and sorting are
/// defaults for new tabs; someone who asks for them means the folders
/// they are looking at, too.
abstract class AssistantOpenPanels {
  void showHidden(bool show);

  /// [field] is a [SortField] name.
  void sort(String field, {required bool ascending});
}

class _WorkspacePanels implements AssistantOpenPanels {
  _WorkspacePanels(this._ref);

  final Ref _ref;

  PanelWorkspace get _workspace => _ref.read(panelWorkspaceProvider.notifier);

  @override
  void showHidden(bool show) {
    for (final id in _ref.read(panelWorkspaceProvider).panelOrder) {
      if (_ref.read(panelStateProvider(id)).activeTab.showHidden != show) {
        _workspace.toggleHidden(id);
      }
    }
  }

  @override
  void sort(String field, {required bool ascending}) {
    final sortField = SortField.values.firstWhere(
      (value) => value.name == field,
      orElse: () => SortField.name,
    );
    final direction = ascending
        ? SortDirection.ascending
        : SortDirection.descending;
    for (final id in _ref.read(panelWorkspaceProvider).panelOrder) {
      // toggleSort picks ascending for a new field and flips the same one.
      if (_ref.read(panelStateProvider(id)).activeTab.sortField != sortField) {
        _workspace.toggleSort(id, sortField);
      }
      if (_ref.read(panelStateProvider(id)).activeTab.sortDirection !=
          direction) {
        _workspace.toggleSort(id, sortField);
      }
    }
  }
}

final assistantOpenPanelsProvider = Provider<AssistantOpenPanels>(
  _WorkspacePanels.new,
);

/// Writes a setting the user approved. Tests replace it.
final assistantSettingsWriterProvider =
    Provider<Future<void> Function(SettingChange)>((ref) {
      return (change) async {
        final settings = ref.read(settingsProvider.notifier);
        final state = ref.read(settingsProvider);
        final value = change.value;
        switch (change.setting) {
          case AssistantSetting.theme:
            await settings.setThemeMode(value as AppThemeMode);
          case AssistantSetting.language:
            await settings.setLocale(Locale(value as String));
          case AssistantSetting.singlePanel:
            await settings.setSinglePanelMode(value as bool);
          case AssistantSetting.showHidden:
            await settings.setShowHiddenByDefault(value as bool);
            ref.read(assistantOpenPanelsProvider).showHidden(value);
          case AssistantSetting.verifyCopies:
            await settings.setVerifyCopies(value as bool);
          case AssistantSetting.animationSounds:
            await settings.setPlayAnimationSounds(value as bool);
          case AssistantSetting.menuFontSize:
            await settings.setMenuFont(
              family: state.menuFontFamily,
              size: value as double,
            );
          case AssistantSetting.panelFontSize:
            await settings.setPanelFont(
              family: state.panelFontFamily,
              size: value as double,
            );
          case AssistantSetting.sortBy:
            await settings.setDefaultSortFieldName(value as String);
            ref
                .read(assistantOpenPanelsProvider)
                .sort(value, ascending: state.defaultSortAscending);
          case AssistantSetting.sortAscending:
            await settings.setDefaultSortAscending(value as bool);
            ref
                .read(assistantOpenPanelsProvider)
                .sort(state.defaultSortFieldName, ascending: value);
          case AssistantSetting.driveDisplay:
            await settings.setDriveDisplayMode(value as DriveDisplayMode);
          case AssistantSetting.filePartSizeMb:
            await settings.setFilePartSizeMb(value as int);
        }
      };
    });
