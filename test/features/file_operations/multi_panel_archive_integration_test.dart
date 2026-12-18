import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/file_operations/archive_service.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_state.dart';
import 'package:fir_file_manager/features/file_operations/multi_panel_transfer_coordinator.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../../core/storage/mock_storage_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('archive space policy keeps the agreed safety margin', () {
    expect(
      ArchiveSpacePolicy.requiredBytes(1024, format: ArchiveFormat.zip),
      1024 + ArchiveSpacePolicy.minimumSafetyBytes,
    );
    expect(
      ArchiveSpacePolicy.requiredBytes(1024, format: ArchiveFormat.tarGz),
      2048 + ArchiveSpacePolicy.minimumSafetyBytes,
    );
  });

  test('ZIP stores a symbolic link target without requiring file content', () {
    final archive = Archive();
    final link = ArchiveFile.string('docs/current', '../releases/v2')
      ..mode = 0xA1FF;
    archive.addFile(link);

    final encoded = ZipEncoder().encode(archive);
    expect(encoded, isNotNull);

    final decoded = ZipDecoder().decodeBytes(encoded);
    final restored = decoded.files.single;
    expect(utf8.decode(restored.readBytes()!), '../releases/v2');
  });

  test(
    'archive manifest uses fast count verification and keeps links as links',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final root = await Directory.systemTemp.createTemp(
        'fir-file-manager-fast-archive-',
      );
      addTearDown(() => root.delete(recursive: true));

      final source = Directory(p.join(root.path, 'source'));
      final outside = Directory(p.join(root.path, 'outside'));
      await source.create();
      await outside.create();
      final visibleFile = File(p.join(source.path, 'visible.txt'));
      final hiddenFile = File(p.join(source.path, '.hidden'));
      final outsideFile = File(p.join(outside.path, 'outside-secret.txt'));
      await visibleFile.writeAsString('visible');
      await hiddenFile.writeAsString('hidden');
      await outsideFile.writeAsString('outside');

      final link = Link(p.join(source.path, 'outside-link.txt'));
      try {
        await link.create(outsideFile.path);
      } on FileSystemException {
        return;
      }

      final service = container.read(archiveServiceProvider.notifier);
      final manifest = await service.createManifest(
        entries: [
          FileEntry(
            name: p.basename(source.path),
            path: source.path,
            isDirectory: true,
          ),
        ],
        sourceProvider: LocalProvider(),
      );

      expect(manifest.totalFiles, 3);
      expect(
        manifest.items
            .where((item) => item.isSymbolicLink)
            .map((item) => item.archivePath),
        contains('source/outside-link.txt'),
      );
      expect(
        manifest.items.map((item) => item.archivePath),
        isNot(contains('source/outside-link.txt/outside-secret.txt')),
      );

      await service
          .compressManifest(
            manifest: manifest,
            destDir: root.path,
            archiveName: 'fast',
            format: ArchiveFormat.zip,
          )
          .last;

      final archive = ZipDecoder().decodeBytes(
        await File(p.join(root.path, 'fast.zip')).readAsBytes(),
      );
      final names = archive.files.map((file) => file.name).toSet();
      expect(
        archive.files.where((file) => !file.isDirectory).length,
        manifest.totalFiles,
      );
      expect(
        names,
        containsAll(<String>[
          'source/visible.txt',
          'source/.hidden',
          'source/outside-link.txt',
        ]),
      );
      expect(
        names,
        isNot(contains('source/outside-link.txt/outside-secret.txt')),
      );
    },
  );

  test('creates the same ZIP archive in every selected local panel', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final temporaryRoot = await Directory.systemTemp.createTemp(
      'fir-file-manager-multi-archive-',
    );
    addTearDown(() => temporaryRoot.delete(recursive: true));

    final sourceDirectory = Directory(p.join(temporaryRoot.path, 'source'));
    final secondTarget = Directory(p.join(temporaryRoot.path, 'target-2'));
    final thirdTarget = Directory(p.join(temporaryRoot.path, 'target-3'));
    await sourceDirectory.create();
    await secondTarget.create();
    await thirdTarget.create();

    final sourceFile = File(p.join(sourceDirectory.path, 'example.txt'));
    await sourceFile.writeAsString('multi-panel archive');
    final entry = FileEntry(
      name: 'example.txt',
      path: sourceFile.path,
      isDirectory: false,
      size: await sourceFile.length(),
    );

    const thirdPanel = PanelId('panel-3');
    const targets = [PanelId.b, thirdPanel];
    final destinationPaths = {
      PanelId.b: secondTarget.path,
      thirdPanel: thirdTarget.path,
    };
    final archiveService = container.read(archiveServiceProvider.notifier);
    final finalProgress = <TransferProgress>[];
    final manifest = await archiveService.createManifest(
      entries: [entry],
      sourceProvider: LocalProvider(),
    );
    expect(manifest.totalFiles, 1);
    expect(manifest.totalBytes, await sourceFile.length());
    await archiveService.checkManifestAvailableSpace(
      manifest: manifest,
      destinationDirectories: destinationPaths.values,
      format: ArchiveFormat.zip,
    );
    var compressionCalls = 0;
    var copyCalls = 0;
    String? sourceArchivePath;

    final result = await const MultiPanelTransferCoordinator().execute(
      operation: TransferOperation.zip,
      targetPanelIds: targets,
      transferTarget: (panelId) async {
        TransferProgress? completed;
        final isFirst = compressionCalls == 0;
        if (isFirst) {
          compressionCalls++;
        } else {
          copyCalls++;
        }
        final stream = isFirst
            ? archiveService.compressManifest(
                manifest: manifest,
                destDir: destinationPaths[panelId]!,
                archiveName: 'bundle',
                format: ArchiveFormat.zip,
              )
            : archiveService.copyArchiveTo(
                manifest: manifest,
                sourceArchivePath: sourceArchivePath!,
                destDir: destinationPaths[panelId]!,
                archiveName: 'bundle',
                format: ArchiveFormat.zip,
              );
        await for (final progress in stream) {
          if (progress.isFinished) completed = progress;
        }
        if (isFirst && completed?.state == TransferState.completed) {
          sourceArchivePath = archiveService.archivePath(
            destinationDirectory: destinationPaths[panelId]!,
            archiveName: 'bundle',
            format: ArchiveFormat.zip,
          );
        }
        return completed!;
      },
      publishFinalProgress: finalProgress.add,
    );

    expect(result.isSuccessful, isTrue);
    expect(compressionCalls, 1);
    expect(copyCalls, 1);
    expect(File(p.join(secondTarget.path, 'bundle.zip')).existsSync(), isTrue);
    expect(File(p.join(thirdTarget.path, 'bundle.zip')).existsSync(), isTrue);
    expect(finalProgress, hasLength(1));
    expect(finalProgress.single.state, TransferState.completed);
  });

  test('streams ZIP, TAR and TAR.GZ including hidden UTF-8 paths', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final root = await Directory.systemTemp.createTemp(
      'fir-file-manager-archive-formats-',
    );
    addTearDown(() => root.delete(recursive: true));

    final source = Directory(p.join(root.path, 'Türkçe klasör'));
    final gitDirectory = Directory(p.join(source.path, '.git'));
    await gitDirectory.create(recursive: true);
    await File(p.join(source.path, 'öğe.txt')).writeAsString('UTF-8 içerik');
    await File(p.join(gitDirectory.path, 'config')).writeAsString('[core]');
    final entry = FileEntry(
      name: p.basename(source.path),
      path: source.path,
      isDirectory: true,
    );
    final service = container.read(archiveServiceProvider.notifier);

    for (final format in ArchiveFormat.values) {
      await for (final progress in service.compress(
        entries: [entry],
        sourceProvider: LocalProvider(),
        destDir: root.path,
        archiveName: format.name,
        format: format,
      )) {
        if (progress.isFinished) {
          expect(progress.state, TransferState.completed);
          expect(progress.totalFiles, 2);
        }
      }
    }

    final zip = ZipDecoder().decodeBytes(
      await File(p.join(root.path, 'zip.zip')).readAsBytes(),
    );
    final tar = TarDecoder().decodeBytes(
      await File(p.join(root.path, 'tar.tar')).readAsBytes(),
    );
    final tarGz = TarDecoder().decodeBytes(
      const GZipDecoder().decodeBytes(
        await File(p.join(root.path, 'tarGz.tar.gz')).readAsBytes(),
      ),
    );
    for (final archive in [zip, tar, tarGz]) {
      final names = archive.files.map((file) => file.name).toSet();
      expect(names, contains('Türkçe klasör/öğe.txt'));
      expect(names, contains('Türkçe klasör/.git/config'));
    }
    expect(
      root.listSync().where((entity) => entity.path.contains('.partial-')),
      isEmpty,
    );
  });

  test(
    'preserves empty and hidden empty directories in every archive format',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final root = await Directory.systemTemp.createTemp(
        'fir-file-manager-empty-archive-directories-',
      );
      addTearDown(() => root.delete(recursive: true));

      final source = Directory(p.join(root.path, 'empty-root'));
      await Directory(p.join(source.path, 'empty')).create(recursive: true);
      await Directory(p.join(source.path, '.hidden-empty')).create();
      final entry = FileEntry(
        name: p.basename(source.path),
        path: source.path,
        isDirectory: true,
      );
      final service = container.read(archiveServiceProvider.notifier);
      final manifest = await service.createManifest(
        entries: [entry],
        sourceProvider: LocalProvider(),
      );
      expect(manifest.totalFiles, 0);
      expect(
        manifest.items
            .where((item) => item.isDirectory)
            .map((item) => item.archivePath),
        containsAll(<String>[
          'empty-root',
          'empty-root/empty',
          'empty-root/.hidden-empty',
        ]),
      );

      for (final format in ArchiveFormat.values) {
        await service
            .compress(
              entries: [entry],
              sourceProvider: LocalProvider(),
              destDir: root.path,
              archiveName: 'empty-${format.name}',
              format: format,
            )
            .last;
        final bytes = await File(
          p.join(
            root.path,
            'empty-${format.name}${switch (format) {
              ArchiveFormat.zip => '.zip',
              ArchiveFormat.tar => '.tar',
              ArchiveFormat.tarGz => '.tar.gz',
            }}',
          ),
        ).readAsBytes();
        final archive = switch (format) {
          ArchiveFormat.zip => ZipDecoder().decodeBytes(bytes),
          ArchiveFormat.tar => TarDecoder().decodeBytes(bytes),
          ArchiveFormat.tarGz => TarDecoder().decodeBytes(
            const GZipDecoder().decodeBytes(bytes),
          ),
        };
        final names = archive.files
            .map((file) => file.name.replaceFirst(RegExp(r'/+$'), ''))
            .toSet();
        expect(
          names,
          containsAll(<String>[
            'empty-root',
            'empty-root/empty',
            'empty-root/.hidden-empty',
          ]),
        );
      }
    },
  );

  test('creates a password-protected ZIP through the shared engine', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final root = await Directory.systemTemp.createTemp(
      'fir-file-manager-password-archive-',
    );
    addTearDown(() => root.delete(recursive: true));
    final source = File(p.join(root.path, 'şifreli-öğe.txt'));
    await source.writeAsString('gizli içerik');
    final service = container.read(archiveServiceProvider.notifier);

    await service
        .compress(
          entries: [
            FileEntry(
              name: p.basename(source.path),
              path: source.path,
              isDirectory: false,
              size: await source.length(),
            ),
          ],
          sourceProvider: LocalProvider(),
          destDir: root.path,
          archiveName: 'korumalı',
          format: ArchiveFormat.zip,
          password: 'güçlü-şifre',
        )
        .last;

    final archive = ZipDecoder().decodeBytes(
      await File(p.join(root.path, 'korumalı.zip')).readAsBytes(),
      password: 'güçlü-şifre',
      verify: true,
    );
    expect(archive.files.single.name, 'şifreli-öğe.txt');
    expect(utf8.decode(archive.files.single.content), 'gizli içerik');
  });

  test('cancel keeps an existing archive and removes partial output', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final root = await Directory.systemTemp.createTemp(
      'fir-file-manager-cancel-archive-',
    );
    addTearDown(() => root.delete(recursive: true));
    final source = File(p.join(root.path, 'large.bin'));
    await source.writeAsBytes(List<int>.filled(1024 * 1024, 7));
    final existing = File(p.join(root.path, 'bundle.zip'));
    await existing.writeAsString('existing archive stays intact');
    final service = container.read(archiveServiceProvider.notifier);
    TransferProgress? finalProgress;

    await for (final progress in service.compress(
      entries: [
        FileEntry(
          name: source.uri.pathSegments.last,
          path: source.path,
          isDirectory: false,
          size: await source.length(),
        ),
      ],
      sourceProvider: LocalProvider(),
      destDir: root.path,
      archiveName: 'bundle',
      format: ArchiveFormat.zip,
    )) {
      if (progress.state == TransferState.inProgress &&
          progress.filesTransferred == 0) {
        service.cancelCurrentOperation();
      }
      if (progress.isFinished) finalProgress = progress;
    }

    expect(finalProgress?.state, TransferState.cancelled);
    expect(await existing.readAsString(), 'existing archive stays intact');
    expect(
      root.listSync().where((entity) => entity.path.contains('.partial-')),
      isEmpty,
    );
  });

  test(
    'rejects non-local archive sources instead of making an empty manifest',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final service = container.read(archiveServiceProvider.notifier);

      expect(
        () => service.createManifest(
          entries: const [],
          sourceProvider: MockStorageProvider(displayName: 'SFTP: test'),
        ),
        throwsA(isA<ArchiveSourceNotSupportedException>()),
      );
    },
  );

  test(
    // Extracting used to delete an existing folder named after the archive
    // (data loss found in the app on 2026-12-15); it now keeps that folder
    // and extracts next to it.
    'extract verifies hidden files and keeps an existing same-name folder',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final root = await Directory.systemTemp.createTemp(
        'fir-extract-verified-',
      );
      addTearDown(() => root.delete(recursive: true));
      final archive = Archive()
        ..addFile(ArchiveFile.string('folder/.hidden', 'secret'))
        ..addFile(ArchiveFile.string('folder/visible.txt', 'visible'));
      final archiveFile = File(p.join(root.path, 'bundle.zip'));
      await archiveFile.writeAsBytes(ZipEncoder().encode(archive));
      final existing = Directory(p.join(root.path, 'bundle'))..createSync();
      await File(p.join(existing.path, 'old.txt')).writeAsString('old');

      final completed = await container
          .read(archiveServiceProvider.notifier)
          .extract(archivePath: archiveFile.path, destDir: root.path)
          .last;

      expect(completed.state, TransferState.completed);
      expect(completed.verification?.isVerified, isTrue);
      expect(
        await File(
          p.join(root.path, 'bundle (2)', 'folder', '.hidden'),
        ).readAsString(),
        'secret',
      );
      expect(
        await File(p.join(root.path, 'bundle', 'old.txt')).readAsString(),
        'old',
      );
      expect(
        await Directory(p.join(root.path, 'bundle', 'folder')).exists(),
        isFalse,
      );
      expect(
        root.listSync().where((entry) => entry.path.contains('.fir-')),
        isEmpty,
      );
    },
  );

  test(
    'extract skips every taken name, files included, and never overwrites',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final root = await Directory.systemTemp.createTemp('fir-extract-unique-');
      addTearDown(() => root.delete(recursive: true));
      final archive = Archive()
        ..addFile(ArchiveFile.string('inside.txt', 'new'));
      final archiveFile = File(p.join(root.path, 'bundle.zip'));
      await archiveFile.writeAsBytes(ZipEncoder().encode(archive));
      final taken = Directory(p.join(root.path, 'bundle'))..createSync();
      await File(p.join(taken.path, 'inside.txt')).writeAsString('old');
      await File(p.join(root.path, 'bundle (2)')).writeAsString('a file');

      final completed = await container
          .read(archiveServiceProvider.notifier)
          .extract(archivePath: archiveFile.path, destDir: root.path)
          .last;

      expect(completed.state, TransferState.completed);
      expect(
        await File(p.join(root.path, 'bundle', 'inside.txt')).readAsString(),
        'old',
      );
      expect(
        await File(p.join(root.path, 'bundle (2)')).readAsString(),
        'a file',
      );
      expect(
        await File(
          p.join(root.path, 'bundle (3)', 'inside.txt'),
        ).readAsString(),
        'new',
      );
    },
  );

  test(
    'extract rejects an archive path that escapes the destination',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final root = await Directory.systemTemp.createTemp(
        'fir-extract-traversal-',
      );
      addTearDown(() => root.delete(recursive: true));
      final archive = Archive()
        ..addFile(ArchiveFile.string('../escape.txt', 'blocked'));
      final archiveFile = File(p.join(root.path, 'malicious.zip'));
      await archiveFile.writeAsBytes(ZipEncoder().encode(archive));

      await expectLater(
        container
            .read(archiveServiceProvider.notifier)
            .extract(archivePath: archiveFile.path, destDir: root.path)
            .drain<void>(),
        throwsA(isA<StateError>()),
      );
      expect(
        await File(p.join(root.parent.path, 'escape.txt')).exists(),
        isFalse,
      );
      expect(await Directory(p.join(root.path, 'malicious')).exists(), isFalse);
    },
  );

  group('isEncryptedZip detection', () {
    test(
      'correctly identifies unencrypted zip files as not encrypted',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final tempDir = await Directory.systemTemp.createTemp(
          'fir-unenc-test-',
        );
        addTearDown(() => tempDir.delete(recursive: true));

        final archive = Archive()
          ..addFile(ArchiveFile.string('hello.txt', 'Hello World'));
        final zipFile = File(p.join(tempDir.path, 'plain.zip'));
        await zipFile.writeAsBytes(ZipEncoder().encode(archive));

        final service = container.read(archiveServiceProvider.notifier);
        final isEncrypted = await service.isEncryptedZip(zipFile.path);

        expect(isEncrypted, isFalse);
      },
    );

    test('correctly identifies encrypted zip files', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final tempDir = await Directory.systemTemp.createTemp('fir-enc-test-');
      addTearDown(() => tempDir.delete(recursive: true));

      final plainFile = File(p.join(tempDir.path, 'data.txt'));
      await plainFile.writeAsString('sensitive data');

      final zipPath = p.join(tempDir.path, 'encrypted.zip');
      final zipRes = await Process.run('zip', [
        '-P',
        'mypassword',
        zipPath,
        plainFile.path,
      ]);
      if (zipRes.exitCode != 0) {
        // In environments without native zip tool, skip native creation
        return;
      }

      final service = container.read(archiveServiceProvider.notifier);
      final isEncrypted = await service.isEncryptedZip(zipPath);

      expect(isEncrypted, isTrue);
    });

    test('returns false for non-zip or nonexistent files', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final service = container.read(archiveServiceProvider.notifier);

      expect(await service.isEncryptedZip('/path/does/not/exist.zip'), isFalse);
      expect(await service.isEncryptedZip('/path/to/archive.tar.gz'), isFalse);
    });
  });
}
