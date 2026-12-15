import 'dart:io';

import 'package:fir_file_manager/core/persistence/app_preferences.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Filesystem-backed PathProvider so AppDatabase can load in the test
/// process. This is a harness detail; the provider behaviours under test are
/// unchanged.
class _FakePathProvider extends PathProviderPlatform {
  Directory get root => _root ??= Directory.systemTemp.createTempSync(
    'fir-fm-atomic-data-',
  );
  Directory? _root;

  @override
  Future<String?> getApplicationSupportPath() async =>
      '${root.path}${Platform.pathSeparator}application-support';

  @override
  Future<String?> getApplicationDocumentsPath() async =>
      '${root.path}${Platform.pathSeparator}documents';

  @override
  Future<String?> getApplicationCachePath() async =>
      '${root.path}${Platform.pathSeparator}cache';

  @override
  Future<String?> getTemporaryPath() async =>
      '${root.path}${Platform.pathSeparator}tmp';
}

class _SecondCopyDeniedProvider extends LocalProvider {
  _SecondCopyDeniedProvider({super.homePathOverride});

  int calls = 0;

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    calls++;
    if (calls == 2) {
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.failed,
        error: 'Access denied',
        errorCode: 5,
      );
      return;
    }
    yield* super.copy(
      sourcePath,
      destProvider,
      destPath,
      options: options,
      cancelToken: cancelToken,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // FileOperationsService verifies copied bytes only when the persisted
  // verifyCopies preference is enabled; enable it for the harness.
  SharedPreferences.setMockInitialValues({'settings_verify_copies': true});
  AppPreferences.resetForTesting();
  PathProviderPlatform.instance = _FakePathProvider();
  test('cancelled local write preserves the previous destination', () async {
    final root = await Directory.systemTemp.createTemp('fir-atomic-write-');
    addTearDown(() => root.delete(recursive: true));
    final target = File(p.join(root.path, 'target.txt'));
    await target.writeAsString('old-content');
    final token = CancelToken();

    Stream<List<int>> input() async* {
      yield List<int>.filled(1024, 1);
      token.cancel();
      yield List<int>.filled(1024, 2);
    }

    final updates = await LocalProvider()
        .write(target.path, input(), cancelToken: token)
        .toList();

    expect(updates.last.state, TransferState.cancelled);
    expect(await target.readAsString(), 'old-content');
    expect(
      root.listSync().where((entry) => entry.path.contains('.fir-part-')),
      isEmpty,
    );
  });

  test('cancelled local copy preserves the previous destination', () async {
    final root = await Directory.systemTemp.createTemp('fir-atomic-copy-');
    addTearDown(() => root.delete(recursive: true));
    final source = File(p.join(root.path, 'source.bin'));
    final target = File(p.join(root.path, 'target.bin'));
    await source.writeAsBytes(List<int>.filled(128 * 1024, 7));
    await target.writeAsString('old-content');
    final token = CancelToken()..cancel();

    final updates = await LocalProvider()
        .copy(source.path, LocalProvider(), target.path, cancelToken: token)
        .toList();

    expect(updates.last.state, TransferState.cancelled);
    expect(await target.readAsString(), 'old-content');
  });

  test('local directory copy preserves a directory symbolic link', () async {
    final root = await Directory.systemTemp.createTemp('fir-link-copy-');
    addTearDown(() => root.delete(recursive: true));
    final source = Directory(p.join(root.path, 'source'))..createSync();
    final outside = Directory(p.join(root.path, 'outside'))..createSync();
    await File(p.join(outside.path, 'keep.txt')).writeAsString('keep');
    final sourceLink = Link(p.join(source.path, 'linked'));
    await sourceLink.create(p.join('..', 'outside'));
    final destination = p.join(root.path, 'destination');

    final updates = await LocalProvider()
        .copy(source.path, LocalProvider(), destination)
        .toList();

    expect(updates.last.state, TransferState.completed);
    final destinationLink = p.join(destination, 'linked');
    expect(
      FileSystemEntity.typeSync(destinationLink, followLinks: false),
      FileSystemEntityType.link,
    );
    expect(await Link(destinationLink).target(), p.join('..', 'outside'));
    expect(
      await File(p.join(destinationLink, 'keep.txt')).readAsString(),
      'keep',
    );
  });

  test(
    'local copy preserves a broken symbolic link without following it',
    () async {
      final root = await Directory.systemTemp.createTemp('fir-broken-link-');
      addTearDown(() => root.delete(recursive: true));
      final source = p.join(root.path, 'broken-source');
      await Link(source).create('missing-target');
      final destination = p.join(root.path, 'broken-destination');
      final provider = LocalProvider();

      final updates = await provider
          .copy(source, LocalProvider(), destination)
          .toList();

      expect(updates.last.state, TransferState.completed);
      expect(await provider.exists(destination), isTrue);
      expect(
        FileSystemEntity.typeSync(destination, followLinks: false),
        FileSystemEntityType.link,
      );
      expect(await Link(destination).target(), 'missing-target');
      await provider.delete(destination);
      expect(await provider.exists(destination), isFalse);
    },
  );

  test(
    'file operation verifies a copied directory symbolic link by target',
    () async {
      final root = await Directory.systemTemp.createTemp('fir-link-operation-');
      addTearDown(() => root.delete(recursive: true));
      final sourceRoot = Directory(p.join(root.path, 'source'))..createSync();
      final outside = Directory(p.join(root.path, 'outside'))..createSync();
      final destinationRoot = Directory(p.join(root.path, 'destination'))
        ..createSync();
      await File(p.join(outside.path, 'keep.txt')).writeAsString('keep');
      await Link(p.join(sourceRoot.path, 'linked'))
          .create(p.join('..', 'outside'));
      final provider = LocalProvider();
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final result = await container
          .read(fileOperationsServiceProvider.notifier)
          .copy(
            sourceProvider: provider,
            entries: [await provider.stat(sourceRoot.path)],
            destProvider: provider,
            destPath: destinationRoot.path,
          );

      final copiedLink = p.join(destinationRoot.path, 'source', 'linked');
      expect(result.state, TransferState.completed);
      expect(result.verification?.isVerified, isTrue);
      expect(
        FileSystemEntity.typeSync(copiedLink, followLinks: false),
        FileSystemEntityType.link,
      );
      expect(await Link(copiedLink).target(), p.join('..', 'outside'));
    },
  );

  test('move rejects a directory target inside its own source tree', () async {
    final root = await Directory.systemTemp.createTemp('fir-descendant-move-');
    addTearDown(() => root.delete(recursive: true));
    final source = Directory(p.join(root.path, 'source'));
    final child = Directory(p.join(source.path, 'child'));
    await child.create(recursive: true);
    await File(p.join(source.path, 'keep.txt')).writeAsString('keep');
    final provider = LocalProvider(homePathOverride: root.path);
    final sourceEntry = await provider.stat(source.path);
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final result = await container
        .read(fileOperationsServiceProvider.notifier)
        .move(
          sourceProvider: provider,
          entries: [sourceEntry],
          destProvider: provider,
          destPath: child.path,
        );

    expect(result.state, TransferState.failed);
    expect(result.error, contains('kendi altına'));
    expect(await source.exists(), isTrue);
    expect(await File(p.join(source.path, 'keep.txt')).readAsString(), 'keep');
    expect(await Directory(p.join(child.path, 'source')).exists(), isFalse);
  });

  test('cancelled overwrite restores the complete previous target', () async {
    final root = await Directory.systemTemp.createTemp(
      'fir-overwrite-rollback-',
    );
    addTearDown(() => root.delete(recursive: true));
    final sourceDir = Directory(p.join(root.path, 'source'))..createSync();
    final destinationDir = Directory(p.join(root.path, 'destination'))
      ..createSync();
    final source = File(p.join(sourceDir.path, 'same.txt'));
    final target = File(p.join(destinationDir.path, 'same.txt'));
    await source.writeAsString('new-content');
    await target.writeAsString('old-content');
    final provider = LocalProvider(homePathOverride: root.path);
    final token = CancelToken()..cancel();
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final result = await container
        .read(fileOperationsServiceProvider.notifier)
        .copy(
          sourceProvider: provider,
          entries: [await provider.stat(source.path)],
          destProvider: provider,
          destPath: destinationDir.path,
          overwriteCallback: (_) async => 'overwrite',
          operationCancelToken: token,
        );

    expect(result.state, TransferState.cancelled);
    expect(await target.readAsString(), 'old-content');
    expect(
      destinationDir.listSync().where(
        (entry) => entry.path.contains('.fir-backup-'),
      ),
      isEmpty,
    );
  });

  test(
    'partial batch move recovery retains every exact source and target',
    () async {
      final root = await Directory.systemTemp.createTemp('fir-batch-recovery-');
      addTearDown(() => root.delete(recursive: true));
      final sourceDir = Directory(p.join(root.path, 'source'))..createSync();
      final destinationDir = Directory(p.join(root.path, 'destination'))
        ..createSync();
      final first = File(p.join(sourceDir.path, 'first.txt'));
      final second = File(p.join(sourceDir.path, 'second.txt'));
      await first.writeAsString('first');
      await second.writeAsString('second');
      final source = _SecondCopyDeniedProvider(homePathOverride: root.path);
      final destination = LocalProvider(homePathOverride: root.path);
      final entries = [
        await source.stat(first.path),
        await source.stat(second.path),
      ];
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final result = await container
          .read(fileOperationsServiceProvider.notifier)
          .move(
            sourceProvider: source,
            entries: entries,
            destProvider: destination,
            destPath: destinationDir.path,
          );

      expect(result.state, TransferState.failed);
      final recovery = result.permissionRecovery;
      expect(recovery, isNotNull);
      expect(recovery!.sourcePaths, [first.path, second.path]);
      expect(recovery.targetPaths, [
        p.join(destinationDir.path, 'first.txt'),
        p.join(destinationDir.path, 'second.txt'),
      ]);
      expect(await first.exists(), isTrue);
      expect(await second.exists(), isTrue);
    },
  );
}
