import 'dart:async';
import 'dart:io';

import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const unsupportedOnWindows =
      'Symbolic-link semantics are not stable on Windows CI';

  test(
    'local copy preserves a relative file symlink instead of copying its target',
    () async {
      final root = await Directory.systemTemp.createTemp('fir-local-link-');
      addTearDown(() => root.delete(recursive: true));

      final sourceDir = Directory(p.join(root.path, 'source'))..createSync();
      final destinationDir = Directory(p.join(root.path, 'destination'))
        ..createSync();
      await File(p.join(sourceDir.path, 'target.txt')).writeAsString('target');
      final sourceLink = Link(p.join(sourceDir.path, 'alias.txt'));
      await sourceLink.create('target.txt');

      final provider = LocalProvider();
      final progress = await provider
          .copy(
            sourceLink.path,
            provider,
            p.join(destinationDir.path, 'alias.txt'),
          )
          .toList();

      expect(progress.last.state, TransferState.completed);
      final destinationLink = Link(p.join(destinationDir.path, 'alias.txt'));
      expect(
        FileSystemEntity.typeSync(destinationLink.path, followLinks: false),
        FileSystemEntityType.link,
      );
      expect(await destinationLink.target(), 'target.txt');
    },
    skip: Platform.isWindows ? unsupportedOnWindows : false,
  );

  test(
    'file operations folder copy and move preserve local symlinks',
    () async {
      final root = await Directory.systemTemp.createTemp('fir-service-links-');
      addTearDown(() => root.delete(recursive: true));

      final sourceParent = Directory(p.join(root.path, 'source-parent'))
        ..createSync();
      final sourceDir = Directory(p.join(sourceParent.path, 'source'))
        ..createSync();
      final copyParent = Directory(p.join(root.path, 'copy-parent'))
        ..createSync();
      final moveParent = Directory(p.join(root.path, 'move-parent'))
        ..createSync();
      await File(p.join(sourceDir.path, 'target.txt')).writeAsString('target');
      await Link(p.join(sourceDir.path, 'alias.txt')).create('target.txt');

      final provider = LocalProvider();
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final service = container.read(fileOperationsServiceProvider.notifier);
      final sourceEntry = await provider.stat(sourceDir.path);

      final copyResult = await service.copy(
        sourceProvider: provider,
        entries: [sourceEntry],
        destProvider: provider,
        destPath: copyParent.path,
      );
      expect(copyResult.state, TransferState.completed);
      final copiedLink = Link(p.join(copyParent.path, 'source', 'alias.txt'));
      expect(
        FileSystemEntity.typeSync(copiedLink.path, followLinks: false),
        FileSystemEntityType.link,
      );
      expect(await copiedLink.target(), 'target.txt');

      final moveResult = await service.move(
        sourceProvider: provider,
        entries: [await provider.stat(sourceDir.path)],
        destProvider: provider,
        destPath: moveParent.path,
      );
      expect(moveResult.state, TransferState.completed);
      expect(await sourceDir.exists(), isFalse);
      final movedLink = Link(p.join(moveParent.path, 'source', 'alias.txt'));
      expect(
        FileSystemEntity.typeSync(movedLink.path, followLinks: false),
        FileSystemEntityType.link,
      );
      expect(await movedLink.target(), 'target.txt');
    },
    skip: Platform.isWindows ? unsupportedOnWindows : false,
  );

  test(
    'local directory copy keeps a directory symlink as a link and does not recurse',
    () async {
      final root = await Directory.systemTemp.createTemp('fir-local-dir-link-');
      addTearDown(() => root.delete(recursive: true));

      final sourceDir = Directory(p.join(root.path, 'source'))..createSync();
      final destinationDir = Directory(p.join(root.path, 'destination'))
        ..createSync();
      final outsideDir = Directory(p.join(root.path, 'outside'))..createSync();
      await File(
        p.join(outsideDir.path, 'outside.txt'),
      ).writeAsString('outside');
      final sourceLink = Link(p.join(sourceDir.path, 'linked-folder'));
      await sourceLink.create('../outside');

      final provider = LocalProvider();
      final progress = await provider
          .copy(sourceDir.path, provider, p.join(destinationDir.path, 'source'))
          .toList();

      expect(progress.last.state, TransferState.completed);
      final destinationLink = Link(
        p.join(destinationDir.path, 'source', 'linked-folder'),
      );
      expect(
        FileSystemEntity.typeSync(destinationLink.path, followLinks: false),
        FileSystemEntityType.link,
      );
      expect(await destinationLink.target(), '../outside');
      expect(
        File(
          p.join(destinationDir.path, 'source', 'linked-folder', 'outside.txt'),
        ).existsSync(),
        isFalse,
      );
      expect(
        await File(p.join(outsideDir.path, 'outside.txt')).readAsString(),
        'outside',
      );
    },
    skip: Platform.isWindows ? unsupportedOnWindows : false,
  );

  test(
    'broken local symlink can be copied, moved, and deleted without touching target',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'fir-local-broken-link-',
      );
      addTearDown(() => root.delete(recursive: true));

      final sourceDir = Directory(p.join(root.path, 'source'))..createSync();
      final destinationDir = Directory(p.join(root.path, 'destination'))
        ..createSync();
      final missingTarget = p.join(root.path, 'does-not-exist.txt');
      final sourceLink = Link(p.join(sourceDir.path, 'broken.txt'));
      await sourceLink.create('../does-not-exist.txt');
      final provider = LocalProvider();

      expect(await provider.exists(sourceLink.path), isTrue);
      final sourceEntry = await provider.stat(sourceLink.path);
      expect(sourceEntry.symlink, isTrue);

      final copiedPath = p.join(destinationDir.path, 'broken.txt');
      final copyProgress = await provider
          .copy(sourceLink.path, provider, copiedPath)
          .toList();
      expect(copyProgress.last.state, TransferState.completed);
      expect(await Link(copiedPath).target(), '../does-not-exist.txt');
      expect(
        FileSystemEntity.typeSync(copiedPath, followLinks: false),
        FileSystemEntityType.link,
      );
      expect(File(missingTarget).existsSync(), isFalse);

      final movedPath = p.join(destinationDir.path, 'moved.txt');
      await provider.move(copiedPath, movedPath);
      expect(await Link(movedPath).target(), '../does-not-exist.txt');
      await provider.delete(movedPath);
      expect(
        FileSystemEntity.typeSync(movedPath, followLinks: false),
        FileSystemEntityType.notFound,
      );
      expect(File(missingTarget).existsSync(), isFalse);
    },
    skip: Platform.isWindows ? unsupportedOnWindows : false,
  );

  test(
    'local copy fails after source is truncated and preserves destination',
    () async {
      final root = await Directory.systemTemp.createTemp('fir-local-truncate-');
      addTearDown(() => root.delete(recursive: true));
      final source = File(p.join(root.path, 'source.bin'))
        ..writeAsBytesSync(List<int>.filled(256 * 1024, 7));
      final destination = File(p.join(root.path, 'destination.bin'))
        ..writeAsStringSync('old destination');
      final provider = LocalProvider();
      final iterator = StreamIterator(
        provider.copy(source.path, provider, destination.path),
      );

      expect(await iterator.moveNext(), isTrue);
      await source.writeAsBytes(const <int>[]);

      expect(
        await iterator.moveNext().timeout(const Duration(seconds: 2)),
        isTrue,
      );
      expect(iterator.current.state, TransferState.failed);
      expect(await destination.readAsString(), 'old destination');
      expect(
        root.listSync().where(
          (entry) => p.basename(entry.path).contains('.fir-partial-'),
        ),
        isEmpty,
      );
    },
    skip: Platform.isWindows ? unsupportedOnWindows : false,
  );

  test(
    'local copy fails after source is appended and preserves destination',
    () async {
      final root = await Directory.systemTemp.createTemp('fir-local-append-');
      addTearDown(() => root.delete(recursive: true));
      final source = File(p.join(root.path, 'source.bin'))
        ..writeAsBytesSync(List<int>.filled(256 * 1024, 7));
      final destination = File(p.join(root.path, 'destination.bin'))
        ..writeAsStringSync('old destination');
      final provider = LocalProvider();
      final iterator = StreamIterator(
        provider.copy(source.path, provider, destination.path),
      );

      expect(await iterator.moveNext(), isTrue);
      await source.writeAsBytes(List<int>.filled(16, 9), mode: FileMode.append);

      TransferState? terminalState;
      for (var i = 0; i < 8; i++) {
        final hasNext = await iterator.moveNext().timeout(
          const Duration(seconds: 2),
        );
        if (!hasNext) break;
        final state = iterator.current.state;
        if (state == TransferState.failed ||
            state == TransferState.completed ||
            state == TransferState.cancelled) {
          terminalState = state;
          break;
        }
      }
      expect(terminalState, TransferState.failed);
      expect(await destination.readAsString(), 'old destination');
      expect(
        root.listSync().where(
          (entry) => p.basename(entry.path).contains('.fir-partial-'),
        ),
        isEmpty,
      );
    },
    skip: Platform.isWindows ? unsupportedOnWindows : false,
  );

  test(
    'file operations reject a destination ancestor symlink into the source tree',
    () async {
      final root = await Directory.systemTemp.createTemp('fir-ancestor-link-');
      addTearDown(() => root.delete(recursive: true));
      final sourceParent = Directory(p.join(root.path, 'source-parent'))
        ..createSync();
      final sourceDir = Directory(p.join(sourceParent.path, 'source'))
        ..createSync();
      await File(p.join(sourceDir.path, 'keep.txt')).writeAsString('keep');
      final destinationLink = Link(p.join(root.path, 'destination-link'));
      await destinationLink.create(sourceParent.path);
      final provider = LocalProvider();
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final service = container.read(fileOperationsServiceProvider.notifier);
      final sourceEntry = await provider.stat(sourceDir.path);

      final copyResult = await service.copy(
        sourceProvider: provider,
        entries: [sourceEntry],
        destProvider: provider,
        destPath: destinationLink.path,
      );

      expect(copyResult.state, TransferState.failed);
      expect(await sourceDir.exists(), isTrue);
      expect(
        await File(p.join(sourceDir.path, 'keep.txt')).readAsString(),
        'keep',
      );
      expect(Directory(p.join(sourceDir.path, 'source')).existsSync(), isFalse);
    },
    skip: Platform.isWindows ? unsupportedOnWindows : false,
  );

  test(
    'pre-cancelled zero-byte local copy preserves its destination',
    () async {
      final root = await Directory.systemTemp.createTemp('fir-zero-copy-');
      addTearDown(() => root.delete(recursive: true));
      final source = File(p.join(root.path, 'source.bin'))..createSync();
      final destination = File(p.join(root.path, 'destination.bin'))
        ..writeAsStringSync('old destination');
      final token = CancelToken()..cancel();

      final updates = await LocalProvider()
          .copy(
            source.path,
            LocalProvider(),
            destination.path,
            cancelToken: token,
          )
          .toList();

      expect(updates.last.state, TransferState.cancelled);
      expect(await destination.readAsString(), 'old destination');
      expect(
        root.listSync().where(
          (entry) => p.basename(entry.path).contains('.fir-partial'),
        ),
        isEmpty,
      );
    },
    skip: Platform.isWindows ? unsupportedOnWindows : false,
  );

  test(
    'pre-cancelled empty local write preserves its destination',
    () async {
      final root = await Directory.systemTemp.createTemp('fir-empty-write-');
      addTearDown(() => root.delete(recursive: true));
      final destination = File(p.join(root.path, 'destination.bin'))
        ..writeAsStringSync('old destination');
      final token = CancelToken()..cancel();

      final updates = await LocalProvider()
          .write(
            destination.path,
            const Stream<List<int>>.empty(),
            cancelToken: token,
          )
          .toList();

      expect(updates.last.state, TransferState.cancelled);
      expect(await destination.readAsString(), 'old destination');
      expect(
        root.listSync().where(
          (entry) => p.basename(entry.path).contains('.fir-partial'),
        ),
        isEmpty,
      );
    },
    skip: Platform.isWindows ? unsupportedOnWindows : false,
  );

  test(
    'recursive local copy emits exactly one terminal event at the end',
    () async {
      final root = await Directory.systemTemp.createTemp('fir-terminal-copy-');
      addTearDown(() => root.delete(recursive: true));
      final source = Directory(p.join(root.path, 'source'))..createSync();
      final destination = Directory(p.join(root.path, 'destination'))
        ..createSync();
      await File(p.join(source.path, 'one.txt')).writeAsString('one');
      final nested = Directory(p.join(source.path, 'nested'))..createSync();
      await File(p.join(nested.path, 'two.txt')).writeAsString('two');

      final updates = await LocalProvider()
          .copy(
            source.path,
            LocalProvider(),
            p.join(destination.path, 'source'),
          )
          .toList();
      final terminal = updates
          .where(
            (progress) =>
                progress.state == TransferState.completed ||
                progress.state == TransferState.failed ||
                progress.state == TransferState.cancelled,
          )
          .toList();

      expect(terminal, hasLength(1));
      expect(updates.last.state, TransferState.completed);
    },
    skip: Platform.isWindows ? unsupportedOnWindows : false,
  );
}
