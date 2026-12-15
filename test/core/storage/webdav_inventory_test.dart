import 'dart:io';

import 'package:dio/dio.dart' as dio;
import 'package:fir_file_manager/core/storage/inventory/file_tree_inventory_service.dart';
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path/path.dart' as p;
import 'package:webdav_client/webdav_client.dart' as webdav;

class _MockWebdavClient extends Mock implements webdav.Client {}

webdav.File _entry(String path, {required bool isDirectory, int size = 0}) =>
    webdav.File(path: path, isDir: isDirectory, size: size);

WebdavProvider _provider(_MockWebdavClient client) => WebdavProvider.withClient(
  profile: ConnectionProfile(type: ConnectionType.webdav, name: 'test'),
  password: null,
  client: client,
);

void main() {
  late _MockWebdavClient client;
  late WebdavProvider provider;

  setUp(() {
    client = _MockWebdavClient();
    provider = _provider(client);
    when(() => client.readDir(any(), any())).thenAnswer((invocation) async {
      switch (invocation.positionalArguments.first as String) {
        case '/':
          return [_entry('/remote', isDirectory: true)];
        case '/remote':
          return [
            _entry('/remote/.config', isDirectory: false, size: 3),
            for (var index = 0; index < 6; index++)
              _entry('/remote/.hidden$index', isDirectory: true),
          ];
        default:
          final match = RegExp(
            r'^/remote/\.hidden(\d+)$',
          ).firstMatch(invocation.positionalArguments.first as String);
          if (match == null) return <webdav.File>[];
          return [
            _entry(
              '/remote/.hidden${match.group(1)}/child.txt',
              isDirectory: false,
              size: 1,
            ),
          ];
      }
    });
  });

  test('stat resolves hidden files and directories', () async {
    final hiddenFile = await provider.stat('/remote/.config');
    final hiddenDirectory = await provider.stat('/remote/.hidden0');

    expect(hiddenFile.name, '.config');
    expect(hiddenFile.size, 3);
    expect(hiddenDirectory.name, '.hidden0');
    expect(hiddenDirectory.isDirectory, isTrue);
  });

  test(
    'stat reports a socket failure during the multipart fallback as a '
    'network error instead of a false NOT_FOUND',
    () async {
      // Regression: stat() used to wrap every non-StorageException as
      // NOT_FOUND, so one dropped connection proved "file missing" and
      // produced bogus verification failures.
      var readDirCalls = 0;
      when(() => client.readDir(any(), any())).thenAnswer((invocation) async {
        readDirCalls++;
        if (readDirCalls == 1) {
          return [_entry('/remote/known.txt', isDirectory: false, size: 1)];
        }
        throw const SocketException('connection reset by peer');
      });

      await expectLater(
        provider.stat('/remote/missing.bin'),
        throwsA(
          isA<StorageException>().having(
            (error) => error.code,
            'code',
            StorageException.networkError,
          ),
        ),
      );
    },
  );

  test(
    'stat reports a receive timeout as TIMEOUT, not NOT_FOUND',
    () async {
      var readDirCalls = 0;
      when(() => client.readDir(any(), any())).thenAnswer((invocation) async {
        readDirCalls++;
        if (readDirCalls == 1) {
          return [_entry('/remote/known.txt', isDirectory: false, size: 1)];
        }
        throw dio.DioException(
          requestOptions: dio.RequestOptions(path: '/remote'),
          type: dio.DioExceptionType.receiveTimeout,
        );
      });

      await expectLater(
        provider.stat('/remote/missing.bin'),
        throwsA(
          isA<StorageException>().having(
            (error) => error.code,
            'code',
            StorageException.timeout,
          ),
        ),
      );
    },
  );

  test(
    'inventory completes for a WebDAV tree with hidden directories',
    () async {
      final inventory = await const FileTreeInventoryService().scan(
        provider,
        '/remote',
      );

      expect(inventory.isComplete, isTrue);
      expect(inventory.issues, isEmpty);
      expect(inventory.byRelativePath.keys, contains('.config'));
      for (var index = 0; index < 6; index++) {
        expect(inventory.byRelativePath, contains('.hidden$index'));
        expect(inventory.byRelativePath, contains('.hidden$index/child.txt'));
      }
    },
  );

  test('copy and sync discover the same hidden WebDAV tree', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final directory = await Directory.systemTemp.createTemp(
      'webdav_inventory_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final destination = LocalProvider();
    final service = container.read(fileOperationsServiceProvider.notifier);
    when(
      () => client.read2File(
        any(),
        any(),
        cancelToken: any(named: 'cancelToken'),
      ),
    ).thenAnswer((invocation) async {
      final remote = invocation.positionalArguments[0] as String;
      await File(
        invocation.positionalArguments[1] as String,
      ).writeAsBytes(remote.endsWith('.config') ? [1, 2, 3] : [42]);
    });
    final syncItems = await service.analyzeSync(
      sourceProvider: provider,
      sourcePath: '/remote',
      destProvider: destination,
      destPath: directory.path,
    );
    expect(
      syncItems.where((item) => !item.sourceEntry.isDirectory),
      hasLength(7),
    );
    final result = await service.copy(
      sourceProvider: provider,
      entries: [await provider.stat('/remote')],
      destProvider: destination,
      destPath: directory.path,
    );
    expect(result.state, TransferState.completed, reason: result.error);
    expect(
      await File(p.join(directory.path, 'remote', '.config')).readAsBytes(),
      [1, 2, 3],
    );
    for (var index = 0; index < 6; index++) {
      expect(
        await File(
          p.join(directory.path, 'remote', '.hidden$index', 'child.txt'),
        ).readAsBytes(),
        [42],
      );
    }
  });
}
