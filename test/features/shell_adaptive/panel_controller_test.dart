import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_state.dart';
import 'package:fir_file_manager/features/shell_adaptive/panel_controller.dart';
import 'package:fir_file_manager/features/shell_adaptive/panel_storage_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('navigate on remote provider tab retains providerId for subfolder', () async {
    final remoteProvider = MockStorageProvider()
      ..addEntry(FileEntry(name: 'docs', path: '/docs', isDirectory: true))
      ..addEntry(FileEntry(name: 'file.txt', path: '/docs/file.txt', isDirectory: false));

    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWithValue(const SettingsState()),
        panelStorageProviderProvider.overrideWith((ref, panelId) => remoteProvider),
      ],
    );
    addTearDown(container.dispose);

    final workspace = container.read(panelWorkspaceProvider.notifier);
    workspace.setProviderAndPath(PanelId.a, 'webdav_test', '/');

    final controller = container.read(panelControllerProvider.notifier);
    await controller.navigate(PanelId.a, '/docs');

    final tab = container.read(panelWorkspaceProvider).panel(PanelId.a).activeTab;
    expect(tab.providerId, 'webdav_test');
    expect(tab.currentPath, '/docs');
  });

  test('navigate on remote provider does not get hijacked to local by /storage or /sdcard paths', () async {
    final remoteProvider = MockStorageProvider()
      ..addEntry(FileEntry(name: 'storage', path: '/storage', isDirectory: true));

    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWithValue(const SettingsState()),
        panelStorageProviderProvider.overrideWith((ref, panelId) => remoteProvider),
      ],
    );
    addTearDown(container.dispose);

    final workspace = container.read(panelWorkspaceProvider.notifier);
    workspace.setProviderAndPath(PanelId.a, 'webdav_test', '/');

    final controller = container.read(panelControllerProvider.notifier);
    await controller.navigate(PanelId.a, '/storage/sub');

    final tab = container.read(panelWorkspaceProvider).panel(PanelId.a).activeTab;
    expect(tab.providerId, 'webdav_test');
    expect(tab.currentPath, '/storage/sub');
  });

  test('navigate with explicit providerId changes provider', () async {
    final provider = MockStorageProvider();
    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWithValue(const SettingsState()),
        panelStorageProviderProvider.overrideWith((ref, panelId) => provider),
      ],
    );
    addTearDown(container.dispose);

    final workspace = container.read(panelWorkspaceProvider.notifier);
    workspace.setProviderAndPath(PanelId.a, 'local', '/home/user');

    final controller = container.read(panelControllerProvider.notifier);
    await controller.navigate(PanelId.a, '/remote_root', providerId: 'sftp_1');

    final tab = container.read(panelWorkspaceProvider).panel(PanelId.a).activeTab;
    expect(tab.providerId, 'sftp_1');
    expect(tab.currentPath, '/remote_root');
  });

  test('navigateUp retains remote providerId', () async {
    final remoteProvider = MockStorageProvider()
      ..addEntry(FileEntry(name: 'docs', path: '/docs', isDirectory: true))
      ..addEntry(FileEntry(name: 'sub', path: '/docs/sub', isDirectory: true));

    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWithValue(const SettingsState()),
        panelStorageProviderProvider.overrideWith((ref, panelId) => remoteProvider),
      ],
    );
    addTearDown(container.dispose);

    final workspace = container.read(panelWorkspaceProvider.notifier);
    workspace.setProviderAndPath(PanelId.a, 'webdav_test', '/docs/sub');

    final controller = container.read(panelControllerProvider.notifier);
    await controller.navigateUp(PanelId.a);

    final tab = container.read(panelWorkspaceProvider).panel(PanelId.a).activeTab;
    expect(tab.providerId, 'webdav_test');
    expect(tab.currentPath, '/docs');
  });
}
