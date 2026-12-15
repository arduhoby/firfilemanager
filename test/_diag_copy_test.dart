import 'dart:io';

import 'package:fir_file_manager/core/storage/inventory/file_tree_inventory_service.dart';
import 'package:fir_file_manager/core/storage/inventory/file_tree_verification_service.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('DIAG copy verify', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final service = container.read(fileOperationsServiceProvider.notifier);
    final local = await Directory.systemTemp.createTemp('diag-local-');
    addTearDown(() => local.delete(recursive: true));
    final factoryRoot = await Directory.systemTemp.createTemp('diag-root-');
    addTearDown(() => factoryRoot.delete(recursive: true));

    final provider = LocalProvider();
    final root = p.join(factoryRoot.path, 'fir-contract-xyz');
    await provider.mkdir(root);
    await provider.mkdir(p.join(root, '.hidden'));
    await provider.mkdir(p.join(root, 'empty-dir'));
    await provider.write(p.join(root, 'özet Türkçe.txt'), Stream.value([0, 1, 2, 127, 255])).toList();
    await provider.write(p.join(root, '.hidden', 'config.txt'), Stream.value([42, 43])).toList();
    await provider.write(p.join(root, 'empty.bin'), Stream.value(<int>[])).toList();

    final inventory = await const FileTreeInventoryService().scan(provider, root);
    for (final item in inventory.items) {
      // ignore: avoid_print
      print('INV rel=${item.relativePath} type=${item.type} size=${item.size} hidden=${item.hidden}');
    }
    addTearDown(() => provider.delete(root));

    final result = await service.copy(
      sourceProvider: provider,
      entries: [await provider.stat(root)],
      destProvider: LocalProvider(),
      destPath: local.path,
    );
    // ignore: avoid_print
    print('RESULT state=${result.state} verified=${result.verification?.isVerified} detail=${result.verification?.detail} processDetail=${result.error}');
    final verification = result.verification;
    if (verification != null) {
      // ignore: avoid_print
      print('V status=${verification.status} expected=${verification.expectedFiles} verifiedFiles=${verification.verifiedFiles} detail=${verification.detail}');
    }

    final destScan = await const FileTreeInventoryService().scan(
      LocalProvider(),
      p.join(local.path, p.basename(root)),
    );
    for (final item in destScan.items) {
      // ignore: avoid_print
      print('DEST rel=${item.relativePath} type=${item.type} size=${item.size} hidden=${item.hidden}');
    }
    for (final issue in destScan.issues) {
      // ignore: avoid_print
      print('DEST ISSUE ${issue.relativePath}: ${issue.message}');
    }
  });
}