import 'dart:io';

import 'package:fir_file_manager/core/storage/inventory/file_tree_inventory_service.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:fir_file_manager/features/file_operations/archive_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// One behavioral suite for real local/mounted/remote targets and simulations.
/// A label never upgrades a simulation into protocol or physical-device proof.
class StorageContractTarget {
  StorageContractTarget(this.provider, this.parentPath, {this.dispose});
  final StorageProvider provider;
  final String parentPath;
  final Future<void> Function()? dispose;
}

void storageContractSuite(
  String label,
  Future<StorageContractTarget> Function() createTarget,
) {
  group(label, () {
    late StorageContractTarget target;
    late String root;
    late Directory local;
    late ProviderContainer container;
    late FileOperationsService service;
    final contents = <String, List<int>>{
      'özet Türkçe.txt': [0, 1, 2, 127, 255],
      '.hidden/config.txt': [42, 43],
      'empty.bin': [],
    };

    setUp(() async {
      container = ProviderContainer();
      addTearDown(container.dispose);
      service = container.read(fileOperationsServiceProvider.notifier);
      local = await Directory.systemTemp.createTemp('fir-contract-local-');
      addTearDown(() => local.delete(recursive: true));
      target = await createTarget();
      addTearDown(() async {
        await target.provider.disconnect();
        await target.dispose?.call();
      });
      final nonce = 'fir-contract-${const Uuid().v4()}';
      root = target.provider.joinPath(target.parentPath, nonce);
      // Never delete an input root or pre-existing user directory.
      expect(target.provider.basename(root), nonce);
      expect(
        target.provider.normalizePath(root),
        isNot(target.provider.normalizePath(target.parentPath)),
      );
      expect(await target.provider.exists(root), isFalse);
      await target.provider.mkdir(root);
      addTearDown(() => target.provider.delete(root));
    });

    Future<void> seed() async {
      await target.provider.mkdir(target.provider.joinPath(root, '.hidden'));
      await target.provider.mkdir(target.provider.joinPath(root, 'empty-dir'));
      for (final item in contents.entries) {
        final updates = await target.provider
            .write(
              target.provider.joinPath(root, item.key),
              Stream.value(item.value),
            )
            .toList();
        expect(updates, isNotEmpty);
        expect(
          updates.last.state,
          TransferState.completed,
          reason: updates.last.error,
        );
      }
    }

    Future<void> expectDownloaded(String path) async {
      for (final item in contents.entries) {
        expect(await File(p.join(path, item.key)).readAsBytes(), item.value);
      }
      expect(await Directory(p.join(path, 'empty-dir')).exists(), isTrue);
    }

    test(
      'mkdir/write/list/stat/read/inventory preserve hidden UTF8 and empty items',
      () async {
        await seed();
        final inventory = await const FileTreeInventoryService().scan(
          target.provider,
          root,
        );
        expect(
          inventory.isComplete,
          isTrue,
          reason: inventory.issues.map((e) => e.message).join('; '),
        );
        expect(inventory.items, hasLength(5));
        final hidden = await target.provider.stat(
          target.provider.joinPath(root, '.hidden'),
        );
        expect(hidden.isDirectory, isTrue);
        for (final item in contents.entries) {
          final updates = await target.provider
              .read(target.provider.joinPath(root, item.key))
              .toList();
          expect(
            updates.last.state,
            TransferState.completed,
            reason: updates.last.error,
          );
        }
      },
    );

    test(
      'copy target to local verifies bytes, hidden and empty directories',
      () async {
        await seed();
        final result = await service.copy(
          sourceProvider: target.provider,
          entries: [await target.provider.stat(root)],
          destProvider: LocalProvider(),
          destPath: local.path,
        );
        expect(result.state, TransferState.completed, reason: result.error);
        expect(result.verification?.isVerified, isTrue);
        await expectDownloaded(
          p.join(local.path, target.provider.basename(root)),
        );
        expect(await target.provider.exists(root), isTrue);
      },
    );

    test('copy local to target and back verifies actual contents', () async {
      final source = File(p.join(local.path, 'upload.txt'));
      await source.writeAsBytes([12, 34, 56]);
      final result = await service.copy(
        sourceProvider: LocalProvider(),
        entries: [await LocalProvider().stat(source.path)],
        destProvider: target.provider,
        destPath: root,
      );
      expect(result.state, TransferState.completed, reason: result.error);
      final returned = File(p.join(local.path, 'returned.txt'));
      final updates = await target.provider
          .copy(
            target.provider.joinPath(root, 'upload.txt'),
            LocalProvider(),
            returned.path,
          )
          .toList();
      expect(
        updates.last.state,
        TransferState.completed,
        reason: updates.last.error,
      );
      expect(await returned.readAsBytes(), [12, 34, 56]);
    });

    test('move removes source only after verified destination', () async {
      await seed();
      final result = await service.move(
        sourceProvider: target.provider,
        entries: [await target.provider.stat(root)],
        destProvider: LocalProvider(),
        destPath: local.path,
      );
      expect(result.state, TransferState.completed, reason: result.error);
      await expectDownloaded(
        p.join(local.path, target.provider.basename(root)),
      );
      expect(await target.provider.exists(root), isFalse);
      // Restore only our disposable empty root for the common cleanup.
      await target.provider.mkdir(root);
    });

    test('rename and delete operate on the requested leaf', () async {
      await seed();
      final path = target.provider.joinPath(root, 'empty.bin');
      await service.rename(
        provider: target.provider,
        entry: await target.provider.stat(path),
        newName: 'renamed.bin',
      );
      final renamed = target.provider.joinPath(root, 'renamed.bin');
      expect(await target.provider.exists(path), isFalse);
      expect(await target.provider.exists(renamed), isTrue);
      await service.delete(
        provider: target.provider,
        entries: [await target.provider.stat(renamed)],
      );
      expect(await target.provider.exists(renamed), isFalse);
      expect(
        await target.provider.exists(
          target.provider.joinPath(root, 'özet Türkçe.txt'),
        ),
        isTrue,
      );
    });

    test('sync analysis and execution preserve the same tree', () async {
      await seed();
      final items = await service.analyzeSync(
        sourceProvider: target.provider,
        sourcePath: root,
        destProvider: LocalProvider(),
        destPath: local.path,
      );
      final result = await service.executeSync(
        sourceProvider: target.provider,
        destProvider: LocalProvider(),
        destPath: local.path,
        selectedItems: items,
      );
      expect(result.failedFiles, 0);
      expect(result.cancelled, isFalse);
      await expectDownloaded(local.path);
    });

    test('cancelled copy cannot complete or delete its source', () async {
      await seed();
      final token = CancelToken()..cancel();
      final result = await service.copy(
        sourceProvider: target.provider,
        entries: [await target.provider.stat(root)],
        destProvider: LocalProvider(),
        destPath: local.path,
        operationCancelToken: token,
      );
      expect(result.state, TransferState.cancelled);
      expect(await target.provider.exists(root), isTrue);
      expect(await local.list().toList(), isEmpty);
    });

    test('archive source capability is explicit', () async {
      await seed();
      final archive = container.read(archiveServiceProvider.notifier);
      final future = archive.createManifest(
        entries: [await target.provider.stat(root)],
        sourceProvider: target.provider,
      );
      if (target.provider is LocalProvider) {
        expect((await future).totalBytes, 7);
      } else {
        await expectLater(
          future,
          throwsA(isA<ArchiveSourceNotSupportedException>()),
        );
      }
    });
  });
}
