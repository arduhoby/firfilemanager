import 'dart:io';

import 'package:fir_file_manager/core/database/app_database.dart';
import 'package:fir_file_manager/core/persistence/app_preferences.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_state.dart';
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
    appSupportDir = Directory.systemTemp.createTempSync('ffm_panel_settings_');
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

  test(
    'fresh panels start neutral and receive a single settings default pass',
    () async {
      SharedPreferences.setMockInitialValues({
        'settings_show_hidden_by_default': true,
        'settings_default_sort_field': 'size',
        'settings_default_sort_ascending': false,
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      // The workspace builds before settings finish loading, so the first tab
      // is neutral and only the listener can apply the persisted defaults.
      final neutral = container
          .read(panelWorkspaceProvider)
          .panel(PanelId.a)
          .activeTab;
      expect(neutral.showHidden, isFalse);
      expect(neutral.sortField, SortField.name);
      expect(neutral.sortDirection, SortDirection.ascending);

      await container.read(settingsProvider.notifier).loaded;
      await Future<void>.delayed(Duration.zero);

      final appliedTab = container
          .read(panelWorkspaceProvider)
          .panel(PanelId.a)
          .activeTab;
      expect(appliedTab.showHidden, isTrue);
      expect(appliedTab.sortField, SortField.size);
      expect(appliedTab.sortDirection, SortDirection.descending);
    },
  );

  test(
    'settings defaults apply once and later setting changes stay ignored',
    () async {
      SharedPreferences.setMockInitialValues({
        'settings_show_hidden_by_default': true,
        'settings_default_sort_field': 'size',
        'settings_default_sort_ascending': false,
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final workspace = container.read(panelWorkspaceProvider.notifier);
      final settings = container.read(settingsProvider.notifier);

      // Force a second loaded transition to simulate a user changing settings.
      await settings.loaded;
      await Future<void>.delayed(Duration.zero);
      expect(
        container
            .read(panelWorkspaceProvider)
            .panel(PanelId.a)
            .activeTab
            .showHidden,
        isTrue,
      );

      await settings.setDefaultSortAscending(true);
      await settings.setShowHiddenByDefault(false);
      await Future<void>.delayed(Duration.zero);

      final tabA = container
          .read(panelWorkspaceProvider)
          .panel(PanelId.a)
          .activeTab;
      expect(tabA.showHidden, isTrue);
      expect(tabA.sortField, SortField.size);
      expect(tabA.sortDirection, SortDirection.descending);

      // A panel added later reads the CURRENT settings, not the applied
      // defaults snapshot: hidden now off, ascending now on, sort still size.
      workspace.addPanel(path: '/third');
      final thirdPanelId = container
          .read(panelWorkspaceProvider)
          .panelOrder
          .last;
      final third = container
          .read(panelWorkspaceProvider)
          .panel(thirdPanelId)
          .activeTab;
      expect(third.showHidden, isFalse);
      expect(third.sortField, SortField.size);
      expect(third.sortDirection, SortDirection.ascending);
    },
  );
}
