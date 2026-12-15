import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

FileEntry _file(String name, {int size = 1, bool isDirectory = false}) =>
    FileEntry(
      name: name,
      path: '/dest/$name',
      isDirectory: isDirectory,
      size: size,
    );

void main() {
  test('upsertEntries inserts without re-listing and keeps sort order', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final panels = container.read(panelWorkspaceProvider.notifier);
    const panelId = PanelId.a;

    panels.setEntries(panelId, [
      _file('b.txt'),
      _file('a.txt'),
      _file('zeta', isDirectory: true),
    ]);
    final before = container
        .read(panelWorkspaceProvider)
        .panel(panelId)
        .activeTab
        .entries
        .map((entry) => entry.name)
        .toList();
    expect(before, ['zeta', 'a.txt', 'b.txt']);

    panels.upsertEntries(panelId, [_file('c.txt')]);
    final after = container
        .read(panelWorkspaceProvider)
        .panel(panelId)
        .activeTab
        .entries
        .map((entry) => entry.name)
        .toList();
    expect(after, ['zeta', 'a.txt', 'b.txt', 'c.txt']);
  });

  test('upsertEntries replaces an existing path instead of duplicating it', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final panels = container.read(panelWorkspaceProvider.notifier);
    const panelId = PanelId.a;

    panels.setEntries(panelId, [_file('a.txt', size: 1)]);
    panels.upsertEntries(panelId, [_file('a.txt', size: 99)]);

    final entries = container
        .read(panelWorkspaceProvider)
        .panel(panelId)
        .activeTab
        .entries;
    expect(entries.length, 1);
    expect(entries.single.size, 99);
  });

  test('upsertEntries does nothing when the entry is unchanged', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final panels = container.read(panelWorkspaceProvider.notifier);
    const panelId = PanelId.a;

    panels.setEntries(panelId, [_file('a.txt')]);
    final first = container
        .read(panelWorkspaceProvider)
        .panel(panelId)
        .activeTab
        .entries;

    panels.upsertEntries(panelId, [_file('a.txt')]);
    final second = container
        .read(panelWorkspaceProvider)
        .panel(panelId)
        .activeTab
        .entries;

    // Same list instance: an identical entry must not churn the panel state.
    expect(identical(first, second), isTrue);
  });
}
