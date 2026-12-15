import 'dart:io';

import 'package:fir_file_manager/core/storage/manual_multipart_provider.dart';
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:flutter_test/flutter_test.dart';

import 'mock_storage_provider.dart';

void main() {
  test(
    'local copy prepares sibling parts then removes them after upload',
    () async {
      final sourceDir = await Directory.systemTemp.createTemp(
        'fir-source-parts-',
      );
      addTearDown(() => sourceDir.delete(recursive: true));
      final source = File(
        '${sourceDir.path}${Platform.pathSeparator}archive.zip',
      );
      await source.writeAsBytes([1, 2, 3, 4, 5, 6]);
      final delegate = MockStorageProvider(
        profile: ConnectionProfile(type: ConnectionType.webdav, name: 'Remote'),
      );
      delegate.seed({
        '/share': FileEntry(name: 'share', path: '/share', isDirectory: true),
      });
      final destination = ManualMultipartProvider(
        delegate: delegate,
        partSizeBytes: 4,
      );

      final updates = await LocalProvider()
          .copy(source.path, destination, '/share/archive.zip')
          .toList();

      expect(updates.last.state, TransferState.completed);
      expect(await File('${source.path}.part0001').exists(), false);
      expect(await File('${source.path}.part0002').exists(), false);
      expect((await delegate.stat('/share/archive.zip.part0001')).size, 4);
      expect((await delegate.stat('/share/archive.zip.part0002')).size, 2);
      expect(await delegate.exists('/share/birlestir_README.txt'), true);
    },
  );

  test('local source parts remain when a remote part fails', () async {
    final sourceDir = await Directory.systemTemp.createTemp(
      'fir-source-parts-',
    );
    addTearDown(() => sourceDir.delete(recursive: true));
    final source = File(
      '${sourceDir.path}${Platform.pathSeparator}archive.zip',
    );
    await source.writeAsBytes([1, 2, 3, 4, 5, 6]);
    final destination = ManualMultipartProvider(
      delegate: _FailingPartProvider(),
      partSizeBytes: 4,
    );

    final updates = await LocalProvider()
        .copy(source.path, destination, '/share/archive.zip')
        .toList();

    expect(updates.last.state, TransferState.failed);
    expect(await File('${source.path}.part0001').exists(), true);
    expect(await File('${source.path}.part0002').exists(), true);
  });

  test('rotates when a part ends exactly at an input chunk boundary', () async {
    final delegate = MockStorageProvider(
      profile: ConnectionProfile(type: ConnectionType.webdav, name: 'Remote'),
    );
    delegate.seed({
      '/share': FileEntry(name: 'share', path: '/share', isDirectory: true),
    });
    final provider = ManualMultipartProvider(
      delegate: delegate,
      partSizeBytes: 4,
    );

    final updates = await provider
        .write(
          '/share/archive.zip',
          Stream<List<int>>.fromIterable([
            [1, 2, 3, 4],
            [5, 6],
          ]),
        )
        .toList();

    expect(updates.last.state, TransferState.completed);
    expect((await delegate.stat('/share/archive.zip.part0001')).size, 4);
    expect((await delegate.stat('/share/archive.zip.part0002')).size, 2);
  });

  test('splits remote writes and uploads manual merge scripts', () async {
    final delegate = MockStorageProvider(
      profile: ConnectionProfile(type: ConnectionType.sftp, name: 'Remote'),
    );
    delegate.seed({
      '/share': FileEntry(name: 'share', path: '/share', isDirectory: true),
    });
    final provider = ManualMultipartProvider(
      delegate: delegate,
      partSizeBytes: 4,
    );

    final updates = await provider
        .write(
          '/share/archive.zip',
          Stream<List<int>>.value([1, 2, 3, 4, 5, 6]),
        )
        .toList();

    expect(updates.last.state, TransferState.completed);
    expect(await delegate.exists('/share/archive.zip'), false);
    expect((await delegate.stat('/share/archive.zip.part0001')).size, 4);
    expect((await delegate.stat('/share/archive.zip.part0002')).size, 2);
    expect(await delegate.exists('/share/birlestir.sh'), true);
    expect(await delegate.exists('/share/birlestir.ps1'), true);
  });

  test('stats and copies a multipart family as one logical file', () async {
    final delegate = MockStorageProvider();
    delegate.seed(
      {
        '/share': FileEntry(name: 'share', path: '/share', isDirectory: true),
        '/share/archive.zip.part0001': FileEntry(
          name: 'archive.zip.part0001',
          path: '/share/archive.zip.part0001',
          isDirectory: false,
          size: 4,
        ),
        '/share/archive.zip.part0002': FileEntry(
          name: 'archive.zip.part0002',
          path: '/share/archive.zip.part0002',
          isDirectory: false,
          size: 2,
        ),
      },
      contents: {
        '/share/archive.zip.part0001': [1, 2, 3, 4],
        '/share/archive.zip.part0002': [5, 6],
      },
    );
    final provider = ManualMultipartProvider(
      delegate: delegate,
      partSizeBytes: 4,
    );
    final destination = MockStorageProvider();

    final logical = await provider.stat('/share/archive.zip');
    final updates = await provider
        .copy('/share/archive.zip', destination, '/copied.zip')
        .toList();

    expect(logical.size, 6);
    expect(updates.last.state, TransferState.completed);
    expect((await destination.stat('/copied.zip')).size, 6);
  });
}

class _FailingPartProvider extends MockStorageProvider {
  _FailingPartProvider()
    : super(
        profile: ConnectionProfile(type: ConnectionType.webdav, name: 'Remote'),
      );

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    if (path.endsWith('.part0002')) {
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: 'expected failure',
      );
      return;
    }
    yield* super.write(path, data, cancelToken: cancelToken);
  }
}
