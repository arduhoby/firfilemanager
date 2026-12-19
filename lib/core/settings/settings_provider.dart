import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../icons/item_icons.dart';
import '../theme/app_fonts.dart';
import '../theme/app_theme.dart';
import '../database/app_database.dart';
import '../persistence/app_preferences.dart';

part 'settings_provider.g.dart';

/// Keys for persisting settings
const _kThemeModeKey = 'settings_theme_mode';
const _kLocaleKey = 'settings_locale';
const _kSinglePanelModeKey = 'settings_single_panel_mode';
const _kBackgroundImagePathKey = 'settings_background_image_path';
const _kBackgroundOpacityKey = 'settings_background_opacity';
const _kActivePanelColorKey = 'settings_active_panel_color';
const _kActivePanelOpacityKey = 'settings_active_panel_opacity';
const _kDriveDisplayModeKey = 'settings_drive_display_mode';

const _kFolderColorsKey = 'settings_folder_colors_map';
const _kPlayAnimationSoundsKey = 'settings_play_animation_sounds';
const _kFilePartSizeMbKey = 'settings_file_part_size_mb';
const _kVerifyCopiesKey = 'settings_verify_copies';
const _kShowHiddenByDefaultKey = 'settings_show_hidden_by_default';
const _kDefaultSortFieldKey = 'settings_default_sort_field';
const _kDefaultSortAscendingKey = 'settings_default_sort_ascending';
const _kItemIconsKey = 'settings_item_icons';
const _kMenuFontFamilyKey = 'settings_menu_font_family';
const _kAssistantEnabledKey = 'settings_assistant_enabled';
const _kAiModelPathKey = 'settings_ai_model_path';
const _kAiOfferAnsweredKey = 'settings_ai_offer_answered';
const _kAiModelFolderKey = 'settings_ai_model_folder';
const _kAiServerPathKey = 'settings_ai_server_path';
const _kAiOllamaModelKey = 'settings_ai_ollama_model';
const _kMenuFontSizeKey = 'settings_menu_font_size';
const _kPanelFontFamilyKey = 'settings_panel_font_family';
const _kPanelFontSizeKey = 'settings_panel_font_size';

/// Ensures every drive shortcut always has one visible representation.
enum DriveDisplayMode { iconOnly, iconAndLabel, labelOnly }

/// Manages app-level settings: theme mode and locale preference.
@Riverpod(keepAlive: true)
class Settings extends _$Settings {
  final _loadedCompleter = Completer<void>();

  Future<void> get loaded => _loadedCompleter.future;

  @override
  SettingsState build() {
    unawaited(_loadSettings());
    return const SettingsState();
  }

  Future<void> _loadSettings() async {
    try {
      final prefs = await AppPreferences.getInstance();
      // SQLite is the canonical settings store. Keep the preferences read as
      // a backwards-compatible fallback for installations created before the
      // database was introduced.
      final db = await AppDatabase.getInstance();
      final dbRows = await db.listSettings();
      final dbValues = <String, Object?>{};
      for (final row in dbRows) {
        try {
          dbValues[row.key] = jsonDecode(row.valueJson);
        } catch (_) {
          // A malformed legacy row must not prevent the rest of the settings
          // from loading; the preferences fallback below remains available.
        }
      }
      Object? value(String key, Object? fallback) =>
          dbValues.containsKey(key) ? dbValues[key] : fallback;

      final themeModeStr =
          value(_kThemeModeKey, prefs.getString(_kThemeModeKey)) as String?;
      final localeStr =
          value(_kLocaleKey, prefs.getString(_kLocaleKey)) as String?;
      final singlePanelStr = value(
        _kSinglePanelModeKey,
        prefs.getString(_kSinglePanelModeKey),
      );

      final themeMode = switch (themeModeStr) {
        'light' => AppThemeMode.light,
        'dark' => AppThemeMode.dark,
        _ => AppThemeMode.system,
      };

      final locale = switch (localeStr) {
        'tr' => const Locale('tr'),
        'en' => const Locale('en'),
        _ => null, // null = follow system
      };

      final bgPath =
          value(
                _kBackgroundImagePathKey,
                prefs.getString(_kBackgroundImagePathKey),
              )
              as String?;
      final bgOpacity =
          (value(
                    _kBackgroundOpacityKey,
                    prefs.getDouble(_kBackgroundOpacityKey),
                  )
                  as num?)
              ?.toDouble() ??
          0.15;
      final activePanelColor =
          (value(_kActivePanelColorKey, prefs.getInt(_kActivePanelColorKey))
                  as num?)
              ?.toInt() ??
          0xFF6750A4;
      final activePanelOpacity =
          ((value(
                            _kActivePanelOpacityKey,
                            prefs.getDouble(_kActivePanelOpacityKey),
                          )
                          as num?)
                      ?.toDouble() ??
                  0.16)
              .clamp(0.05, 0.5)
              .toDouble();
      final driveDisplayMode = switch (value(
        _kDriveDisplayModeKey,
        prefs.getString(_kDriveDisplayModeKey),
      )) {
        'iconAndLabel' => DriveDisplayMode.iconAndLabel,
        'labelOnly' => DriveDisplayMode.labelOnly,
        _ => DriveDisplayMode.iconOnly,
      };
      final playAnimationSounds =
          value(
                _kPlayAnimationSoundsKey,
                prefs.getBool(_kPlayAnimationSoundsKey),
              )
              as bool? ??
          true;
      final filePartSizeMb =
          ((value(_kFilePartSizeMbKey, prefs.getInt(_kFilePartSizeMbKey))
                          as num?)
                      ?.toInt() ??
                  95)
              .clamp(1, 99);
      final verifyCopies =
          value(_kVerifyCopiesKey, prefs.getBool(_kVerifyCopiesKey)) as bool? ??
          false;
      final showHiddenByDefault =
          value(_kShowHiddenByDefaultKey, prefs.getBool(_kShowHiddenByDefaultKey))
                  as bool? ??
              false;
      final defaultSortFieldStr =
          value(_kDefaultSortFieldKey, prefs.getString(_kDefaultSortFieldKey))
                  as String? ??
              'name';
      final defaultSortAscending =
          value(
                    _kDefaultSortAscendingKey,
                    prefs.getBool(_kDefaultSortAscendingKey),
                  )
                  as bool? ??
              true;

      // Load custom folder colors
      final storedColors = value(
        _kFolderColorsKey,
        prefs.getStringList(_kFolderColorsKey),
      );
      final colorsList = storedColors is Map
          ? storedColors.entries
                .map((entry) => '${entry.key}::${entry.value}')
                .toList()
          : (storedColors as List?)?.map((item) => item.toString()).toList() ??
                [];
      final folderColors = <String, int>{};
      for (final item in colorsList) {
        final parts = item.split('::');
        if (parts.length == 2) {
          final colorVal = int.tryParse(parts[1]);
          if (colorVal != null) {
            folderColors[parts[0]] = colorVal;
          }
        }
      }

      // Custom drive/connection icons: a JSON map of item key to choice. A
      // malformed entry is skipped so the others still load.
      final itemIcons = <String, ItemIconChoice>{};
      final storedIcons = value(_kItemIconsKey, null);
      if (storedIcons is Map) {
        for (final entry in storedIcons.entries) {
          final choice = ItemIconChoice.fromJson(entry.value);
          if (choice != null) itemIcons[entry.key.toString()] = choice;
        }
      }

      // Fonts: a null family means the system font (menu) or the menu font
      // (panel). Sizes are body text points, clamped to the supported range.
      final menuFontFamily = value(_kMenuFontFamilyKey, null) as String?;
      final assistantEnabled =
          value(_kAssistantEnabledKey, null) as bool? ?? false;
      final aiModelPath = value(_kAiModelPathKey, null) as String?;
      final aiModelFolder = value(_kAiModelFolderKey, null) as String?;
      final aiOfferAnswered =
          value(_kAiOfferAnsweredKey, null) as bool? ?? false;
      final aiServerPath = value(_kAiServerPathKey, null) as String?;
      final aiOllamaModel = value(_kAiOllamaModelKey, null) as String?;
      final panelFontFamily = value(_kPanelFontFamilyKey, null) as String?;
      double fontSize(String key) => AppFonts.clampSize(
        (value(key, null) as num?)?.toDouble() ?? AppFonts.defaultSize,
      );

      state = state.copyWith(
        themeMode: themeMode,
        locale: locale,
        singlePanelMode: singlePanelStr == true || singlePanelStr == 'true',
        backgroundImagePath: bgPath,
        backgroundOpacity: bgOpacity,
        activePanelColorValue: activePanelColor,
        activePanelOpacity: activePanelOpacity,
        driveDisplayMode: driveDisplayMode,
        folderColors: folderColors,
        itemIcons: itemIcons,
        playAnimationSounds: playAnimationSounds,
        filePartSizeMb: filePartSizeMb,
        verifyCopies: verifyCopies,
        menuFontFamily: menuFontFamily,
        menuFontSize: fontSize(_kMenuFontSizeKey),
        panelFontFamily: panelFontFamily,
        panelFontSize: fontSize(_kPanelFontSizeKey),
        showHiddenByDefault: showHiddenByDefault,
        defaultSortFieldName: defaultSortFieldStr,
        defaultSortAscending: defaultSortAscending,
        assistantEnabled: assistantEnabled,
        aiModelPath: aiModelPath,
        aiServerPath: aiServerPath,
        aiOllamaModel: aiOllamaModel,
        aiOfferAnswered: aiOfferAnswered,
        aiModelFolder: aiModelFolder,
        loaded: true,
      );
    } catch (_) {
      state = state.copyWith(loaded: true);
    } finally {
      if (!_loadedCompleter.isCompleted) _loadedCompleter.complete();
    }
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _saveToDatabase(_kThemeModeKey, mode.name);
  }

  Future<void> setSinglePanelMode(bool isSingle) async {
    state = state.copyWith(singlePanelMode: isSingle);
    await _saveToDatabase(_kSinglePanelModeKey, isSingle);
  }

  Future<void> setLocale(Locale? locale) async {
    state = state.copyWith(locale: locale);
    await _saveToDatabase(_kLocaleKey, locale?.languageCode);
  }

  Future<void> setBackgroundImagePath(String? path) async {
    state = state.copyWith(
      backgroundImagePath: path,
      clearBackgroundPath: path == null,
    );
    await _saveToDatabase(_kBackgroundImagePathKey, path);
  }

  Future<void> setBackgroundOpacity(double opacity) async {
    state = state.copyWith(backgroundOpacity: opacity);
    await _saveToDatabase(_kBackgroundOpacityKey, opacity);
  }

  Future<void> setActivePanelColor(Color color) async {
    state = state.copyWith(activePanelColorValue: color.toARGB32());
    await _saveToDatabase(_kActivePanelColorKey, color.toARGB32());
  }

  Future<void> setActivePanelOpacity(double opacity) async {
    final value = opacity.clamp(0.05, 0.5).toDouble();
    state = state.copyWith(activePanelOpacity: value);
    await _saveToDatabase(_kActivePanelOpacityKey, value);
  }

  Future<void> setDriveDisplayMode(DriveDisplayMode mode) async {
    state = state.copyWith(driveDisplayMode: mode);
    await _saveToDatabase(_kDriveDisplayModeKey, mode.name);
  }

  Future<void> setFolderColor(String folderPath, Color? color) async {
    final updatedColors = Map<String, int>.from(state.folderColors);
    if (color == null) {
      updatedColors.remove(folderPath);
    } else {
      updatedColors[folderPath] = color.toARGB32();
    }
    state = state.copyWith(folderColors: updatedColors);

    final colorsList = updatedColors.entries
        .map((e) => '${e.key}::${e.value}')
        .toList();
    await _saveToDatabase(_kFolderColorsKey, colorsList);
  }

  /// Sets the icon of the item at [key] (see [ItemIconKeys]); null restores
  /// the item's default icon.
  Future<void> setItemIcon(String key, ItemIconChoice? choice) async {
    final updated = Map<String, ItemIconChoice>.from(state.itemIcons);
    if (choice == null) {
      updated.remove(key);
    } else {
      updated[key] = choice;
    }
    state = state.copyWith(itemIcons: updated);
    await _saveToDatabase(_kItemIconsKey, {
      for (final entry in updated.entries) entry.key: entry.value.toJson(),
    });
  }

  Future<void> setPlayAnimationSounds(bool playSounds) async {
    state = state.copyWith(playAnimationSounds: playSounds);
    await _saveToDatabase(_kPlayAnimationSoundsKey, playSounds);
  }

  Future<void> setFilePartSizeMb(int sizeMb) async {
    if (sizeMb < 1 || sizeMb > 99) return;
    state = state.copyWith(filePartSizeMb: sizeMb);
    await _saveToDatabase(_kFilePartSizeMbKey, sizeMb);
  }

  /// Font for menus, dialogs and the rest of the app; a null [family] is
  /// the system font.
  Future<void> setMenuFont({
    required String? family,
    required double size,
  }) async {
    final clamped = AppFonts.clampSize(size);
    state = state.copyWith(
      menuFontFamily: family,
      clearMenuFontFamily: family == null,
      menuFontSize: clamped,
    );
    await _saveToDatabase(_kMenuFontFamilyKey, family);
    await _saveToDatabase(_kMenuFontSizeKey, clamped);
  }

  /// Font for the file lists; a null [family] follows the menu font.
  Future<void> setPanelFont({
    required String? family,
    required double size,
  }) async {
    final clamped = AppFonts.clampSize(size);
    state = state.copyWith(
      panelFontFamily: family,
      clearPanelFontFamily: family == null,
      panelFontSize: clamped,
    );
    await _saveToDatabase(_kPanelFontFamilyKey, family);
    await _saveToDatabase(_kPanelFontSizeKey, clamped);
  }

  Future<void> setVerifyCopies(bool value) async {
    state = state.copyWith(verifyCopies: value);
    await _saveToDatabase(_kVerifyCopiesKey, value);
  }

  Future<void> setAssistantEnabled(bool value) async {
    state = state.copyWith(assistantEnabled: value);
    await _saveToDatabase(_kAssistantEnabledKey, value);
  }

  /// Where the model is downloaded; null uses the app's own folder.
  Future<void> setAiModelFolder(String? path) async {
    state = path == null
        ? state.copyWith(clearAiModelFolder: true)
        : state.copyWith(aiModelFolder: path);
    await _saveToDatabase(_kAiModelFolderKey, path);
  }

  /// The one-time question about downloading the assistant's model was
  /// answered, either way.
  Future<void> setAiOfferAnswered() async {
    state = state.copyWith(aiOfferAnswered: true);
    await _saveToDatabase(_kAiOfferAnsweredKey, true);
  }

  /// The local model file; null uses the default location.
  Future<void> setAiModelPath(String? path) async {
    state = state.copyWith(aiModelPath: path, clearAiModelPath: path == null);
    await _saveToDatabase(_kAiModelPathKey, path);
  }

  /// The llama-server program; null finds it automatically.
  Future<void> setAiServerPath(String? path) async {
    state = state.copyWith(aiServerPath: path, clearAiServerPath: path == null);
    await _saveToDatabase(_kAiServerPathKey, path);
  }

  /// The Ollama model that answers; null uses the app's own model.
  Future<void> setAiOllamaModel(String? name) async {
    state = state.copyWith(
      aiOllamaModel: name,
      clearAiOllamaModel: name == null,
    );
    await _saveToDatabase(_kAiOllamaModelKey, name);
  }

  Future<void> setShowHiddenByDefault(bool value) async {
    state = state.copyWith(showHiddenByDefault: value);
    await _saveToDatabase(_kShowHiddenByDefaultKey, value);
  }

  Future<void> setDefaultSortFieldName(String name) async {
    state = state.copyWith(defaultSortFieldName: name);
    await _saveToDatabase(_kDefaultSortFieldKey, name);
  }

  Future<void> setDefaultSortAscending(bool ascending) async {
    state = state.copyWith(defaultSortAscending: ascending);
    await _saveToDatabase(_kDefaultSortAscendingKey, ascending);
  }

  Future<void> _saveToDatabase(String key, Object? value) async {
    await (await AppDatabase.getInstance()).setSetting(key, jsonEncode(value));
  }
}

/// Immutable state for [Settings]
class SettingsState {
  const SettingsState({
    this.themeMode = AppThemeMode.system,
    this.locale,
    this.singlePanelMode = false,
    this.loaded = false,
    this.backgroundImagePath,
    this.backgroundOpacity = 0.15,
    this.activePanelColorValue = 0xFF6750A4,
    this.activePanelOpacity = 0.16,
    this.driveDisplayMode = DriveDisplayMode.iconOnly,
    this.folderColors = const {},
    this.itemIcons = const {},
    this.playAnimationSounds = true,
    this.filePartSizeMb = 95,
    this.verifyCopies = false,
    this.menuFontFamily,
    this.menuFontSize = AppFonts.defaultSize,
    this.panelFontFamily,
    this.panelFontSize = AppFonts.defaultSize,
    this.showHiddenByDefault = false,
    this.defaultSortFieldName = 'name',
    this.defaultSortAscending = true,
    this.assistantEnabled = false,
    this.aiModelPath,
    this.aiServerPath,
    this.aiOllamaModel,
    this.aiOfferAnswered = false,
    this.aiModelFolder,
  });

  final AppThemeMode themeMode;
  final Locale? locale;
  final bool singlePanelMode;
  final bool loaded;
  final String? backgroundImagePath;
  final double backgroundOpacity;
  final int activePanelColorValue;
  final double activePanelOpacity;
  final DriveDisplayMode driveDisplayMode;
  final Map<String, int> folderColors;

  /// The user's drive and connection icons, by [ItemIconKeys] key.
  final Map<String, ItemIconChoice> itemIcons;
  final bool playAnimationSounds;
  final int filePartSizeMb;
  final bool verifyCopies;

  /// Menu font family; null is the system font.
  final String? menuFontFamily;
  final double menuFontSize;

  /// File-list font family; null follows [menuFontFamily].
  final String? panelFontFamily;
  final double panelFontSize;
  final bool showHiddenByDefault;
  final String defaultSortFieldName;
  final bool defaultSortAscending;

  /// Whether the assistant button and panel are shown.
  final bool assistantEnabled;

  /// The local model file; null uses the default location.
  final String? aiModelPath;

  /// Whether the user has answered the first-start model question.
  final bool aiOfferAnswered;

  /// Where the model is downloaded; null uses the app's own folder.
  final String? aiModelFolder;

  /// The llama-server program; null finds it automatically.
  final String? aiServerPath;

  /// The Ollama model that answers; null uses the app's own model.
  final String? aiOllamaModel;

  /// Convert [AppThemeMode] to Flutter's [ThemeMode]
  ThemeMode get flutterThemeMode => switch (themeMode) {
    AppThemeMode.light => ThemeMode.light,
    AppThemeMode.dark => ThemeMode.dark,
    AppThemeMode.system => ThemeMode.system,
  };

  SettingsState copyWith({
    AppThemeMode? themeMode,
    Locale? locale,
    bool? singlePanelMode,
    bool? loaded,
    String? backgroundImagePath,
    bool clearBackgroundPath = false,
    double? backgroundOpacity,
    int? activePanelColorValue,
    double? activePanelOpacity,
    DriveDisplayMode? driveDisplayMode,
    Map<String, int>? folderColors,
    Map<String, ItemIconChoice>? itemIcons,
    bool? playAnimationSounds,
    int? filePartSizeMb,
    bool? verifyCopies,
    String? menuFontFamily,
    bool clearMenuFontFamily = false,
    double? menuFontSize,
    String? panelFontFamily,
    bool clearPanelFontFamily = false,
    double? panelFontSize,
    bool? showHiddenByDefault,
    String? defaultSortFieldName,
    bool? defaultSortAscending,
    bool? assistantEnabled,
    String? aiModelPath,
    bool clearAiModelPath = false,
    bool? aiOfferAnswered,
    String? aiModelFolder,
    bool clearAiModelFolder = false,
    String? aiServerPath,
    bool clearAiServerPath = false,
    String? aiOllamaModel,
    bool clearAiOllamaModel = false,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      locale: locale ?? this.locale,
      singlePanelMode: singlePanelMode ?? this.singlePanelMode,
      loaded: loaded ?? this.loaded,
      backgroundImagePath: clearBackgroundPath
          ? null
          : (backgroundImagePath ?? this.backgroundImagePath),
      backgroundOpacity: backgroundOpacity ?? this.backgroundOpacity,
      activePanelColorValue:
          activePanelColorValue ?? this.activePanelColorValue,
      activePanelOpacity: activePanelOpacity ?? this.activePanelOpacity,
      driveDisplayMode: driveDisplayMode ?? this.driveDisplayMode,
      folderColors: folderColors ?? this.folderColors,
      itemIcons: itemIcons ?? this.itemIcons,
      playAnimationSounds: playAnimationSounds ?? this.playAnimationSounds,
      filePartSizeMb: filePartSizeMb ?? this.filePartSizeMb,
      verifyCopies: verifyCopies ?? this.verifyCopies,
      menuFontFamily: clearMenuFontFamily
          ? null
          : menuFontFamily ?? this.menuFontFamily,
      menuFontSize: menuFontSize ?? this.menuFontSize,
      panelFontFamily: clearPanelFontFamily
          ? null
          : panelFontFamily ?? this.panelFontFamily,
      panelFontSize: panelFontSize ?? this.panelFontSize,
      showHiddenByDefault: showHiddenByDefault ?? this.showHiddenByDefault,
      defaultSortFieldName:
          defaultSortFieldName ?? this.defaultSortFieldName,
      defaultSortAscending: defaultSortAscending ?? this.defaultSortAscending,
      assistantEnabled: assistantEnabled ?? this.assistantEnabled,
      aiModelPath: clearAiModelPath ? null : aiModelPath ?? this.aiModelPath,
      aiOfferAnswered: aiOfferAnswered ?? this.aiOfferAnswered,
      aiModelFolder: clearAiModelFolder
          ? null
          : aiModelFolder ?? this.aiModelFolder,
      aiServerPath: clearAiServerPath
          ? null
          : aiServerPath ?? this.aiServerPath,
      aiOllamaModel: clearAiOllamaModel
          ? null
          : aiOllamaModel ?? this.aiOllamaModel,
    );
  }
}
