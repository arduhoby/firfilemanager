import '../../core/settings/settings_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../l10n/generated/app_localizations.dart' as gen;
import 'assistant_settings.dart';

String settingLabel(gen.AppLocalizations l10n, AssistantSetting setting) =>
    switch (setting) {
      AssistantSetting.theme => l10n.settingsTheme,
      AssistantSetting.language => l10n.settingsLanguage,
      AssistantSetting.singlePanel => l10n.assistantSettingSinglePanel,
      AssistantSetting.showHidden => l10n.assistantSettingShowHidden,
      AssistantSetting.verifyCopies => l10n.assistantSettingVerifyCopies,
      AssistantSetting.animationSounds => l10n.assistantSettingAnimationSounds,
      AssistantSetting.menuFontSize => l10n.assistantSettingMenuFontSize,
      AssistantSetting.panelFontSize => l10n.assistantSettingPanelFontSize,
      AssistantSetting.sortBy => l10n.assistantSettingSortBy,
      AssistantSetting.sortAscending => l10n.assistantSettingSortAscending,
      AssistantSetting.driveDisplay => l10n.assistantSettingDriveDisplay,
      AssistantSetting.filePartSizeMb => l10n.assistantSettingFilePartSize,
    };

/// A setting's value in words: "Koyu", "Açık", "Azalan", "16".
String settingValueText(
  gen.AppLocalizations l10n,
  AssistantSetting setting,
  Object value,
) => switch ((setting, value)) {
  (_, AppThemeMode.dark) => l10n.settingsThemeDark,
  (_, AppThemeMode.light) => l10n.settingsThemeLight,
  (_, AppThemeMode.system) => l10n.settingsThemeSystem,
  (_, DriveDisplayMode.iconOnly) => l10n.assistantValueIconOnly,
  (_, DriveDisplayMode.labelOnly) => l10n.assistantValueLabelOnly,
  (_, DriveDisplayMode.iconAndLabel) => l10n.assistantValueIconAndLabel,
  (AssistantSetting.language, 'tr') => 'Türkçe',
  (AssistantSetting.language, 'en') => 'English',
  (AssistantSetting.language, _) => l10n.assistantValueSystemLanguage,
  (AssistantSetting.sortAscending, true) => l10n.assistantValueAscending,
  (AssistantSetting.sortAscending, false) => l10n.assistantValueDescending,
  (AssistantSetting.sortBy, 'name') => l10n.assistantValueSortName,
  (AssistantSetting.sortBy, 'date') => l10n.assistantValueSortDate,
  (AssistantSetting.sortBy, 'size') => l10n.assistantValueSortSize,
  (AssistantSetting.sortBy, 'type') => l10n.assistantValueSortType,
  (_, true) => l10n.assistantValueOn,
  (_, false) => l10n.assistantValueOff,
  (_, final double size) =>
    size == size.roundToDouble() ? '${size.round()}' : '$size',
  _ => '$value',
};
