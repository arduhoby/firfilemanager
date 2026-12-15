import 'dart:io';

import 'package:fir_file_manager/core/database/app_database.dart';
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
}
