import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_state.dart';
import 'package:fir_file_manager/features/shell_adaptive/panel_command_controller.dart';
import 'package:fir_file_manager/features/shell_adaptive/panel_storage_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

void main() {
  test('parser preserves quoted spaces and Windows backslashes', () {
    expect(
      PanelCommandController.parse(
        r'copy "C:\My Files\source.txt" "D:\Target Folder"',
      ),
      <String>['copy', r'C:\My Files\source.txt', r'D:\Target Folder'],
    );
    expect(
      () => PanelCommandController.parse('copy "unfinished'),
      throwsFormatException,
    );
  });

  test('shell output decoder preserves malformed Windows output as text', () async {
    final lines = await PanelCommandController.decodeShellOutput(
      Stream<List<int>>.value(<int>[0x6f, 0x6b, 0x0a, 0xff, 0x0a]),
    ).toList();

    expect(lines, <String>['ok', '\uFFFD']);
  });

  test('panel command history and output stay isolated by PanelId', () async {
    final provider = _provider();
    final container = ProviderContainer(
      overrides: [
        panelStorageProviderProvider.overrideWith((ref, panelId) => provider),
      ],
    );
    addTearDown(container.dispose);
    final workspace = container.read(panelWorkspaceProvider.notifier);
    workspace.setPath(PanelId.a, '/a');
    workspace.setPath(PanelId.b, '/b');

    await container
        .read(panelCommandProvider(PanelId.a).notifier)
        .execute('pwd');

    final left = container.read(panelCommandProvider(PanelId.a));
    final rightBefore = container.read(panelCommandProvider(PanelId.b));
    expect(left.history, <String>['pwd']);
    expect(left.output, contains('/a'));
    expect(rightBefore.history, isEmpty);
    expect(rightBefore.output, isEmpty);

    await container
        .read(panelCommandProvider(PanelId.b).notifier)
        .execute('pwd');
    final rightAfter = container.read(panelCommandProvider(PanelId.b));
    expect(rightAfter.output, contains('/b'));
    expect(
      container.read(panelCommandProvider(PanelId.a)).output,
      contains('/a'),
    );
  });

  test(
    'typed commands copy, move, create and delete through providers',
    () async {
      final provider = _provider();
      provider.addEntry(
        FileEntry(
          name: 'copy.txt',
          path: '/a/copy.txt',
          isDirectory: false,
          size: 4,
        ),
        content: <int>[1, 2, 3, 4],
      );
      provider.addEntry(
        FileEntry(
          name: 'move.txt',
          path: '/a/move.txt',
          isDirectory: false,
          size: 3,
        ),
        content: <int>[5, 6, 7],
      );
      final container = ProviderContainer(
        overrides: [
          panelStorageProviderProvider.overrideWith((ref, panelId) => provider),
        ],
      );
      addTearDown(container.dispose);
      container.read(panelWorkspaceProvider.notifier).setPath(PanelId.a, '/a');
      final commands = container.read(panelCommandProvider(PanelId.a).notifier);

      await commands.execute('mkdir docs');
      await commands.execute('touch empty.txt');
      await commands.execute('copy copy.txt /b');
      await commands.execute('move move.txt /b');
      await commands.execute('del empty.txt', confirm: (_) async => true);

      expect(await provider.exists('/a/docs'), isTrue);
      expect(await provider.exists('/a/empty.txt'), isFalse);
      expect(await provider.exists('/b/copy.txt'), isTrue);
      expect(await provider.exists('/b/move.txt'), isTrue);
      expect(await provider.exists('/a/move.txt'), isFalse);
      expect(container.read(panelCommandProvider(PanelId.a)).exitCode, 0);
    },
  );

  test('raw shell is rejected for a remote provider', () async {
    final provider = _provider();
    final container = ProviderContainer(
      overrides: [
        panelStorageProviderProvider.overrideWith((ref, panelId) => provider),
      ],
    );
    addTearDown(container.dispose);
    container.read(panelWorkspaceProvider.notifier).setPath(PanelId.a, '/a');

    await container
        .read(panelCommandProvider(PanelId.a).notifier)
        .execute('!echo unsafe', confirm: (_) async => true);

    final state = container.read(panelCommandProvider(PanelId.a));
    expect(state.exitCode, 1);
    expect(state.error, contains('Kabuk komutları'));
  });
}

MockStorageProvider _provider() {
  final provider = MockStorageProvider(displayName: 'SFTP');
  provider.seed(<String, FileEntry>{
    '/': FileEntry(name: '/', path: '/', isDirectory: true),
    '/a': FileEntry(name: 'a', path: '/a', isDirectory: true),
    '/b': FileEntry(name: 'b', path: '/b', isDirectory: true),
  });
  return provider;
}
