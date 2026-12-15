import 'dart:convert';
import 'dart:io';

import 'package:fir_file_manager/core/storage/inventory/file_tree_inventory.dart';
import 'package:fir_file_manager/core/storage/inventory/file_tree_inventory_service.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'mock_storage_provider.dart';

class _RootLookupFailingProvider extends MockStorageProvider {
  @override
  Future<FileEntry> stat(String path) {
    throw StateError('Access denied for $path');
  }
}

/// Counts provider round-trips to pin the "no extra stat per directory"
/// rule of the scan walk (remote scans were paying two calls per directory).
class _CountingProvider extends MockStorageProvider {
  final List<String> statCalls = [];
  final List<String> listCalls = [];

  @override
  Future<FileEntry> stat(String path) {
    statCalls.add(path);
    return super.stat(path);
  }

  @override
  Future<List<FileEntry>> list(String path, [ListOptions? options]) {
    listCalls.add(path);
    return super.list(path, options);
  }
}

void main() {
  late Directory temporaryDirectory;
  const service = FileTreeInventoryService();

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'fir_file_tree_inventory_',
    );
  });

  tearDown(() async {
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  test('includes hidden nested files without content hashing', () async {
    final gitDirectory = Directory(p.join(temporaryDirectory.path, '.git'));
    await gitDirectory.create(recursive: true);
    await File(p.join(gitDirectory.path, 'config')).writeAsString('[core]');
    await File(p.join(temporaryDirectory.path, '.env')).writeAsString('A=1');
    await File(
      p.join(temporaryDirectory.path, 'visible.txt'),
    ).writeAsString('visible');

    final inventory = await service.scan(
      LocalProvider(),
      temporaryDirectory.path,
    );

    expect(inventory.isComplete, isTrue);
    expect(inventory.fileCount, 3);
    expect(
      inventory.byRelativePath.keys,
      containsAll(<String>['.git', '.git/config', '.env', 'visible.txt']),
    );
    expect(inventory.byRelativePath['.git']!.hidden, isTrue);
    expect(inventory.byRelativePath['.env']!.hidden, isTrue);
  });

  test(
    'regression: all 4292 previously omitted hidden files enter manifest',
    () async {
      final fixtureFile = File(
        p.join(
          Directory.current.path,
          'test',
          'fixtures',
          'missing_4292_case.json',
        ),
      );
      final fixture =
          jsonDecode(await fixtureFile.readAsString()) as Map<String, dynamic>;
      final regressionCount = fixture['regressionCount'] as int;
      final hiddenPrefix = fixture['hiddenPrefix'] as String;
      final visibleFile = fixture['visibleFile'] as String;

      for (var index = 0; index < regressionCount; index++) {
        await File(
          p.join(
            temporaryDirectory.path,
            '$hiddenPrefix${index.toString().padLeft(4, '0')}',
          ),
        ).writeAsBytes(const <int>[]);
      }
      await File(
        p.join(temporaryDirectory.path, visibleFile),
      ).writeAsString('control');

      final inventory = await service.scan(
        LocalProvider(),
        temporaryDirectory.path,
      );

      expect(inventory.isComplete, isTrue);
      expect(inventory.fileCount, regressionCount + 1);
      expect(inventory.hiddenCount, regressionCount);
      expect(inventory.byRelativePath, hasLength(regressionCount + 1));
      expect(inventory.byRelativePath, contains(visibleFile));
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'uses the provider namespace for remote trees and includes hidden items',
    () async {
      final provider = MockStorageProvider();
      provider.seed({
        '/remote': FileEntry(
          name: 'remote',
          path: '/remote',
          isDirectory: true,
        ),
        '/remote/.env': FileEntry(
          name: '.env',
          path: '/remote/.env',
          isDirectory: false,
          size: 1,
        ),
        '/remote/docs': FileEntry(
          name: 'docs',
          path: '/remote/docs',
          isDirectory: true,
        ),
        '/remote/docs/readme.txt': FileEntry(
          name: 'readme.txt',
          path: '/remote/docs/readme.txt',
          isDirectory: false,
          size: 4,
        ),
      });

      final inventory = await service.scan(provider, '/remote');

      expect(inventory.isComplete, isTrue);
      expect(
        inventory.byRelativePath.keys,
        containsAll(['.env', 'docs', 'docs/readme.txt']),
      );
      expect(inventory.byRelativePath['.env']!.provider, same(provider));
      expect(inventory.byRelativePath['.env']!.sourcePath, '/remote/.env');
    },
  );

  test('reports a failed root lookup as an incomplete inventory', () async {
    final inventory = await service.scan(
      _RootLookupFailingProvider(),
      '/unreadable',
    );

    expect(inventory.isComplete, isFalse);
    expect(inventory.items, isEmpty);
    expect(inventory.issues.single.type, FileTreeInventoryIssueType.unreadable);
    expect(inventory.issues.single.relativePath, isEmpty);
  });

  test(
    'walks subdirectories without an extra stat per directory (remote round-trips)',
    () async {
      final provider = _CountingProvider();
      provider.seed({
        '/remote': FileEntry(
          name: 'remote',
          path: '/remote',
          isDirectory: true,
        ),
        '/remote/a': FileEntry(
          name: 'a',
          path: '/remote/a',
          isDirectory: true,
        ),
        '/remote/a/deep': FileEntry(
          name: 'deep',
          path: '/remote/a/deep',
          isDirectory: true,
        ),
        '/remote/a/deep/file.txt': FileEntry(
          name: 'file.txt',
          path: '/remote/a/deep/file.txt',
          isDirectory: false,
          size: 2,
        ),
        '/remote/b': FileEntry(
          name: 'b',
          path: '/remote/b',
          isDirectory: true,
        ),
      });

      final inventory = await service.scan(provider, '/remote');

      expect(inventory.isComplete, isTrue);
      // One stat for the root only; every subdirectory reuses the FileEntry
      // already returned by its parent's list(), so remote scans issue a
      // single round-trip per directory instead of two.
      expect(provider.statCalls, ['/remote']);
      expect(
        provider.listCalls.toSet(),
        containsAll(<String>['/remote', '/remote/a', '/remote/b']),
      );
    },
  );

  test(
    'reports cancellation instead of a complete partial inventory',
    () async {
      final token = CancelToken()..cancel();
      await File(
        p.join(temporaryDirectory.path, 'file.txt'),
      ).writeAsString('x');

      final inventory = await service.scan(
        LocalProvider(),
        temporaryDirectory.path,
        cancelToken: token,
      );

      expect(inventory.isComplete, isFalse);
      expect(inventory.items, isEmpty);
      expect(
        inventory.issues.single.type,
        FileTreeInventoryIssueType.cancelled,
      );
    },
  );

  test(
    'publishes discovered files, bytes, and current path during a scan',
    () async {
      await File(
        p.join(temporaryDirectory.path, 'first.txt'),
      ).writeAsString('abc');
      final nested = Directory(p.join(temporaryDirectory.path, 'nested'));
      await nested.create();
      await File(p.join(nested.path, 'second.txt')).writeAsString('defg');
      final updates = <FileTreeInventoryProgress>[];

      final inventory = await service.scan(
        LocalProvider(),
        temporaryDirectory.path,
        onProgress: updates.add,
      );

      expect(inventory.isComplete, isTrue);
      expect(updates, isNotEmpty);
      expect(updates.last.filesDiscovered, 2);
      expect(updates.last.directoriesDiscovered, 1);
      expect(updates.last.bytesDiscovered, 7);
      expect(updates.last.currentPath, isNotEmpty);
    },
  );

  test('counts a local directory link once without following it', () async {
    final selectedRoot = Directory(p.join(temporaryDirectory.path, 'selected'))
      ..createSync();
    final outsideRoot = Directory(p.join(temporaryDirectory.path, 'outside'))
      ..createSync();
    await File(p.join(outsideRoot.path, 'secret.txt')).writeAsString('Fir');
    final link = Link(p.join(selectedRoot.path, 'linked'));
    await link.create(outsideRoot.path);

    final inventory = await service.scan(LocalProvider(), selectedRoot.path);

    expect(inventory.isComplete, isTrue);
    final linkedDirectory = inventory.byRelativePath['linked'];
    expect(linkedDirectory, isNotNull);
    expect(linkedDirectory!.type, FileTreeEntryType.symbolicLink);
    expect(linkedDirectory.symbolicLinkTarget, isNotNull);
    expect(inventory.byRelativePath, isNot(contains('linked/secret.txt')));
    expect(inventory.logicalFileCount, 1);
  });

  test(
    'includes two visible links that resolve to the same directory',
    () async {
      final selectedRoot = Directory(
        p.join(temporaryDirectory.path, 'selected'),
      )..createSync();
      final outsideRoot = Directory(p.join(temporaryDirectory.path, 'outside'))
        ..createSync();
      await File(p.join(outsideRoot.path, 'shared.txt')).writeAsString('Fir');
      await Link(p.join(selectedRoot.path, 'first')).create(outsideRoot.path);
      await Link(p.join(selectedRoot.path, 'second')).create(outsideRoot.path);

      final inventory = await service.scan(LocalProvider(), selectedRoot.path);

      expect(inventory.isComplete, isTrue);
      expect(
        inventory.byRelativePath.keys,
        containsAll(<String>['first', 'second']),
      );
      expect(inventory.byRelativePath, isNot(contains('first/shared.txt')));
      expect(inventory.byRelativePath, isNot(contains('second/shared.txt')));
      expect(inventory.logicalFileCount, 2);
      expect(
        inventory.issues.where(
          (issue) => issue.type == FileTreeInventoryIssueType.cycleDetected,
        ),
        isEmpty,
      );
    },
  );
}
