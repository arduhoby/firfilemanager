import 'package:fir_file_manager/core/commands/command_context.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/features/context_menu/commands/command_predicates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final webdavPartOne = FileEntry(
    name: 'archive.tar.gz.part0001',
    path: '/share/archive.tar.gz.part0001',
    isDirectory: false,
    size: 95,
  );
  final webdavPartTwo = FileEntry(
    name: 'archive.tar.gz.part0002',
    path: '/share/archive.tar.gz.part0002',
    isDirectory: false,
    size: 7,
  );

  test('WebDAV part family exposes merge command', () {
    final context = CommandContext(
      sourcePanelId: 'left',
      providerId: 'webdav-profile',
      currentPath: '/share',
      selectedEntries: [webdavPartOne, webdavPartTwo],
    );

    final availability = CommandPredicates.canMergeFileParts(context);

    expect(availability.visible, isTrue);
    expect(availability.enabled, isTrue);
  });

  test('WebDAV split remains visible but disabled', () {
    final context = CommandContext(
      sourcePanelId: 'left',
      providerId: 'webdav-profile',
      currentPath: '/share',
      selectedEntries: [webdavPartOne],
    );

    final availability = CommandPredicates.canSplitFile(context);

    expect(availability.visible, isTrue);
    expect(availability.enabled, isFalse);
  });
}
