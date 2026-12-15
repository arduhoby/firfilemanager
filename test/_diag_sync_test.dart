import 'dart:io';

import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('DIAG sync', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final service = container.read(fileOperationsServiceProvider.notifier);
    final local = await Directory.systemTemp.createTemp('diag-sync-local-');
    addTearDown(() => local.delete(recursive: true));
    final factoryRoot = await Directory.systemTemp.createTemp('diag-sync-root-');
    addTearDown(() => factoryRoot.delete(recursive: true));

    final provider = LocalProvider();
    final root = p.join(factoryRoot.path, 'fir-contract-sync');
    await provider.mkdir(root);
    await provider.mkdir(p.join(root, '.hidden'));
    await provider.mkdir(p.join(root, 'empty-dir'));
    await provider.write(p.join(root, 'özet Türkçe.txt'), Stream.value([0, 1, 2, 127, 255])).toList();
    await provider.write(p.join(root, '.hidden', 'config.txt'), Stream.value([42, 43])).toList();
    await provider.write(p.join(root, 'empty.bin'), Stream.value(<int>[])).toList();
    addTearDown(() => provider.delete(root));

    final items = await service.analyzeSync(
      sourceProvider: provider,
      sourcePath: root,
      destProvider: LocalProvider(),
      destPath: local.path,
    );
    for (final item in items) {
      // ignore: avoid_print
      print('SYNCITEM rel=${item.relativePath} status=${item.status} selected=${item.isSelected} error=${item.error}');
    }
    final result = await service.executeSync(
      sourceProvider: provider,
      destProvider: LocalProvider(),
      destPath: local.path,
      selectedItems: items,
    );
    // ignore: avoid_print
    print('SYNCRESULT created=${result.createdFiles} updated=${result.updatedFiles} failed=${result.failedFiles} cancelled=${result.cancelled}');
    for (final failure in result.failures) {
      // ignore: avoid_print
      print('SYNCFAIL rel=${failure.relativePath} msg=${failure.message}');
    }
  });

  test('DIAG cancelled copy', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final service = container.read(fileOperationsServiceProvider.notifier);
    final local = await Directory.systemTemp.createTemp('diag-cancel-local-');
    addTearDown(() => local.delete(recursive: true));
    final factoryRoot = await Directory.systemTemp.createTemp('diag-cancel-root-');
    addTearDown(() => factoryRoot.delete(recursive: true));

    final provider = LocalProvider();
    final root = p.join(factoryRoot.path, 'fir-contract-cancel');
    await provider.mkdir(root);
    await provider.mkdir(p.join(root, '.hidden'));
    await provider.write(p.join(root, 'özet Türkçe.txt'), Stream.value([0, 1, 2, 127, 255])).toList();
    await provider.write(p.join(root, '.hidden', 'config.txt'), Stream.value([42, 43])).toList();
    await provider.write(p.join(root, 'empty.bin'), Stream.value(<int>[])).toList();
    addTearDown(() => provider.delete(root));

    final token = CancelToken()..cancel();
    final result = await service.copy(
      sourceProvider: provider,
      entries: [await provider.stat(root)],
      destProvider: LocalProvider(),
      destPath: local.path,
      operationCancelToken: token,
    );
    // ignore: avoid_print
    print('CANCELRESULT state=${result.state} error=${result.error} verified=${result.verification?.status}');
    final list = await local.list().toList();
    for (final entity in list) {
      // ignore: avoid_print
      print('CANCELDEST ${entity.path}');
    }
  });
}