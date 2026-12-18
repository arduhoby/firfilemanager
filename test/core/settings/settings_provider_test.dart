import 'dart:io';

import 'package:fir_file_manager/core/database/app_database.dart';
import 'package:fir_file_manager/core/icons/item_icons.dart';
import 'package:fir_file_manager/core/persistence/app_preferences.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _pathProviderChannel = MethodChannel('plugins.flutter.io/path_provider');

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  // The app support directory drives the SQLite file location. Every test
  // gets its own directory so the canonical settings store stays isolated.
  late Directory appSupportDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AppPreferences.resetForTesting();
    await AppDatabase.resetForTesting();
    appSupportDir = Directory.systemTemp.createTempSync('ffm_settings_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _pathProviderChannel,
      (call) async => appSupportDir.path,
    );
  });

  tearDown(() async {
    await AppDatabase.resetForTesting();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _pathProviderChannel,
      null,
    );
    try {
      await appSupportDir.delete(recursive: true);
    } catch (_) {}
  });

  test('copy verification defaults off and persists the user choice', () async {
    expect(const SettingsState().verifyCopies, isFalse);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final settings = container.read(settingsProvider.notifier);
    await settings.loaded;
    await settings.setVerifyCopies(true);

    expect(container.read(settingsProvider).verifyCopies, isTrue);
    expect(
      (await (await AppDatabase.getInstance()).getSetting(
        'settings_verify_copies',
      ))?.valueJson,
      'true',
    );

    await settings.setVerifyCopies(false);
  });

  test('legacy panel defaults load and the database wins after a save', () async {
    SharedPreferences.setMockInitialValues({
      'settings_show_hidden_by_default': true,
      'settings_default_sort_field': 'size',
      'settings_default_sort_ascending': false,
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final settings = container.read(settingsProvider.notifier);
    await settings.loaded;

    final loaded = container.read(settingsProvider);
    expect(loaded.showHiddenByDefault, isTrue);
    expect(loaded.defaultSortFieldName, 'size');
    expect(loaded.defaultSortAscending, isFalse);

    await settings.setDefaultSortFieldName('date');

    // A second container must read the saved database value, not the stale
    // legacy preference fallback.
    final db = await AppDatabase.getInstance();
    expect(
      (await db.getSetting('settings_default_sort_field'))?.valueJson,
      '"date"',
    );
    final second = ProviderContainer();
    addTearDown(second.dispose);
    await second.read(settingsProvider.notifier).loaded;
    expect(second.read(settingsProvider).defaultSortFieldName, 'date');
  });

  test('folder colors round-trip through the path::ARGB list format', () async {
    const color = Color(0xFF3366CC);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final settings = container.read(settingsProvider.notifier);
    await settings.loaded;
    await settings.setFolderColor('/tmp/alpha', color);

    expect(container.read(settingsProvider).folderColors, {
      '/tmp/alpha': color.toARGB32(),
    });

    final db = await AppDatabase.getInstance();
    final stored = (await db.getSetting('settings_folder_colors_map'))?.valueJson;
    expect(stored, '["/tmp/alpha::${color.toARGB32()}"]');

    final reloaded = ProviderContainer();
    addTearDown(reloaded.dispose);
    await reloaded.read(settingsProvider.notifier).loaded;
    expect(reloaded.read(settingsProvider).folderColors['/tmp/alpha'], color.toARGB32());

    await settings.setFolderColor('/tmp/alpha', null);
    expect(container.read(settingsProvider).folderColors, isEmpty);
    expect(
      (await db.getSetting('settings_folder_colors_map'))?.valueJson,
      '[]',
    );
  });

  // One stored icon per item: the drive bar and the sidebar both read it,
  // so changing it in one place changes it in the other.
  test('item icons persist per item and reset to the default', () async {
    const choice = ItemIconChoice(iconId: 'router', colorValue: 0xFF2E6B57);

    final container = ProviderContainer();
    addTearDown(container.dispose);
    final settings = container.read(settingsProvider.notifier);
    await settings.loaded;
    await settings.setItemIcon('connection:raspi', choice);
    await settings.setItemIcon('local:/', const ItemIconChoice(iconId: 'home'));

    final reloaded = ProviderContainer();
    addTearDown(reloaded.dispose);
    await reloaded.read(settingsProvider.notifier).loaded;
    expect(reloaded.read(settingsProvider).itemIcons, {
      'connection:raspi': choice,
      'local:/': const ItemIconChoice(iconId: 'home'),
    });

    await settings.setItemIcon('connection:raspi', null);
    expect(container.read(settingsProvider).itemIcons.keys, ['local:/']);

    final again = ProviderContainer();
    addTearDown(again.dispose);
    await again.read(settingsProvider.notifier).loaded;
    expect(again.read(settingsProvider).itemIcons.keys, ['local:/']);
  });

  test('a malformed stored icon entry is skipped, the rest load', () async {
    final db = await AppDatabase.getInstance();
    await db.setSetting(
      'settings_item_icons',
      '{"connection:a":{"icon":"dns"},"connection:b":"bozuk","local:/":{}}',
    );

    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(settingsProvider.notifier).loaded;
    expect(container.read(settingsProvider).itemIcons, {
      'connection:a': const ItemIconChoice(iconId: 'dns'),
    });
  });

  test('menu and panel fonts persist, and null restores the default', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final settings = container.read(settingsProvider.notifier);
    await settings.loaded;

    expect(container.read(settingsProvider).menuFontFamily, isNull);
    expect(container.read(settingsProvider).menuFontSize, 14);
    expect(container.read(settingsProvider).panelFontFamily, isNull);
    expect(container.read(settingsProvider).panelFontSize, 14);

    await settings.setMenuFont(family: 'Avenir', size: 15);
    await settings.setPanelFont(family: 'Menlo', size: 30);

    final reloaded = ProviderContainer();
    addTearDown(reloaded.dispose);
    await reloaded.read(settingsProvider.notifier).loaded;
    final state = reloaded.read(settingsProvider);
    expect(state.menuFontFamily, 'Avenir');
    expect(state.menuFontSize, 15);
    expect(state.panelFontFamily, 'Menlo');
    expect(state.panelFontSize, 20, reason: 'sizes are clamped to 10-20');

    await settings.setMenuFont(family: null, size: 14);
    final again = ProviderContainer();
    addTearDown(again.dispose);
    await again.read(settingsProvider.notifier).loaded;
    expect(again.read(settingsProvider).menuFontFamily, isNull);
    expect(again.read(settingsProvider).panelFontFamily, 'Menlo');
  });
}
