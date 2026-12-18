import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart' as dio;
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_provider.dart';
import 'mock_storage_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:webdav_client/webdav_client.dart' as webdav;

class _MockWebdavClient extends Mock implements webdav.Client {}

class _RecordingProvider extends MockStorageProvider {
  List<int>? lastBytes;

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    final bytes = <int>[];
    await for (final chunk in data) {
      bytes.addAll(chunk);
    }
    lastBytes = bytes;
    yield* super.write(path, Stream.value(bytes), cancelToken: cancelToken);
  }
}

WebdavProvider _provider(_MockWebdavClient client, {int chunkSize = 4}) =>
    WebdavProvider.withClient(
      profile: ConnectionProfile(type: ConnectionType.webdav, name: 'test'),
      password: null,
      client: client,
      chunkSize: chunkSize,
      // The mocked client implements webdav_client's own write only.
      directUploads: false,
    );

webdav.File _remoteFile(String path, int size) =>
    webdav.File(path: path, isDir: false, size: size);

void _configureRemote(_MockWebdavClient client, Map<String, List<int>> remote) {
  Future<List<webdav.File>> readDir(Invocation invocation) async {
    final parent = invocation.positionalArguments[0] as String;
    return remote.entries
        .where(
          (entry) =>
              entry.key.substring(0, entry.key.lastIndexOf('/')) == parent,
        )
        .map((entry) => _remoteFile(entry.key, entry.value.length))
        .toList();
  }

  when(() => client.readDir(any())).thenAnswer(readDir);
  when(() => client.readDir(any(), any())).thenAnswer(readDir);
  when(
    () => client.writeFromFile(
      any(),
      any(),
      cancelToken: any(named: 'cancelToken'),
    ),
  ).thenAnswer((invocation) async {
    final localPath = invocation.positionalArguments[0] as String;
    final remotePath = invocation.positionalArguments[1] as String;
    remote[remotePath] = await File(localPath).readAsBytes();
  });
  when(() => client.rename(any(), any(), any())).thenAnswer((invocation) async {
    final source = invocation.positionalArguments[0] as String;
    final destination = invocation.positionalArguments[1] as String;
    final bytes = remote.remove(source);
    if (bytes != null) remote[destination] = bytes;
  });
  when(() => client.remove(any())).thenAnswer((invocation) async {
    remote.remove(invocation.positionalArguments[0] as String);
  });
}

void main() {
  test('uploads a file at the threshold to its original path', () async {
    final client = _MockWebdavClient();
    final remote = <String, List<int>>{};
    _configureRemote(client, remote);

    final updates = await _provider(
      client,
    ).write('/docs/exact.bin', Stream.value(<int>[1, 2, 3, 4])).toList();

    expect(updates.last.state, TransferState.completed);
    expect(remote, {
      '/docs/exact.bin': [1, 2, 3, 4],
    });
  });

  test(
    'splits input chunks crossing the boundary and preserves bytes',
    () async {
      final client = _MockWebdavClient();
      final remote = <String, List<int>>{};
      _configureRemote(client, remote);

      final updates = await _provider(client)
          .write(
            '/docs/movie.bin',
            Stream.value(<int>[10, 11, 12, 13, 14, 15, 16]),
          )
          .toList();

      expect(updates.last.state, TransferState.completed);
      expect(
        remote.keys,
        containsAll(['/docs/movie.bin.part0001', '/docs/movie.bin.part0002']),
      );
      expect(remote['/docs/movie.bin.part0001'], [10, 11, 12, 13]);
      expect(remote['/docs/movie.bin.part0002'], [14, 15, 16]);
      expect(
        String.fromCharCodes(remote['/docs/birlestir.sh']!),
        contains('macOS / Linux'),
      );
      expect(
        String.fromCharCodes(remote['/docs/birlestir.sh']!),
        isNot(contains('SHA-256')),
      );
      expect(
        String.fromCharCodes(remote['/docs/birlestir.ps1']!),
        contains('Windows PowerShell'),
      );
      expect(
        String.fromCharCodes(remote['/docs/birlestir.ps1']!),
        isNot(contains('SHA-256')),
      );
      expect(
        String.fromCharCodes(remote['/docs/birlestir_README.txt']!),
        contains('sh birlestir.sh "dosya-adi"'),
      );
    },
  );

  test('overwrites existing multipart helper files', () async {
    final client = _MockWebdavClient();
    final remote = <String, List<int>>{
      '/docs/birlestir.sh': [111, 108, 100],
      '/docs/birlestir.ps1': [111, 108, 100],
      '/docs/birlestir_README.txt': [111, 108, 100],
    };
    _configureRemote(client, remote);

    final updates = await _provider(
      client,
    ).write('/docs/movie.bin', Stream.value(<int>[1, 2, 3, 4, 5])).toList();

    expect(updates.last.state, TransferState.completed);
    expect(
      String.fromCharCodes(remote['/docs/birlestir.sh']!),
      contains('cat'),
    );
    expect(
      String.fromCharCodes(remote['/docs/birlestir.ps1']!),
      contains('PowerShell'),
    );
    expect(
      String.fromCharCodes(remote['/docs/birlestir_README.txt']!),
      contains('parcali aktarim'),
    );
  });

  test('keeps multipart upload completed when helper upload fails', () async {
    final client = _MockWebdavClient();
    final remote = <String, List<int>>{};
    _configureRemote(client, remote);
    when(
      () => client.writeFromFile(
        any(),
        any(),
        cancelToken: any(named: 'cancelToken'),
      ),
    ).thenAnswer((invocation) async {
      final localPath = invocation.positionalArguments[0] as String;
      final remotePath = invocation.positionalArguments[1] as String;
      if (remotePath.endsWith('birlestir.sh')) {
        throw Exception('Bad Gateway');
      }
      remote[remotePath] = await File(localPath).readAsBytes();
    });

    final updates = await _provider(
      client,
    ).write('/docs/movie.bin', Stream.value(<int>[1, 2, 3, 4, 5])).toList();

    expect(updates.last.state, TransferState.completed);
    expect(updates.last.verification?.isVerified, isTrue);
    expect(updates.last.verification?.detail, contains('birlestir.sh'));
    expect(remote['/docs/movie.bin.part0001'], [1, 2, 3, 4]);
    expect(remote['/docs/movie.bin.part0002'], [5]);
    expect(remote.keys, isNot(contains('/docs/birlestir.sh')));
  });

  test(
    'falls back to direct PUT when publishing a staged part with MOVE fails',
    () async {
      final client = _MockWebdavClient();
      final remote = <String, List<int>>{};
      _configureRemote(client, remote);
      when(() => client.rename(any(), any(), any())).thenAnswer((
        invocation,
      ) async {
        final source = invocation.positionalArguments[0] as String;
        if (source.contains('webdav-upload')) {
          throw Exception('MOVE not supported');
        }
      });

      final updates = await _provider(client)
          .write('/docs/movie.bin', Stream.value(<int>[1, 2, 3, 4, 5, 6]))
          .toList();

      expect(updates.last.state, TransferState.completed);
      expect(remote['/docs/movie.bin.part0001'], [1, 2, 3, 4]);
      expect(remote['/docs/movie.bin.part0002'], [5, 6]);
    },
  );

  test(
    'falls back to direct multipart PUT when hidden staging names are rejected',
    () async {
      final client = _MockWebdavClient();
      final remote = <String, List<int>>{};
      _configureRemote(client, remote);
      when(
        () => client.writeFromFile(
          any(),
          any(),
          cancelToken: any(named: 'cancelToken'),
        ),
      ).thenAnswer((invocation) async {
        final localPath = invocation.positionalArguments[0] as String;
        final remotePath = invocation.positionalArguments[1] as String;
        if (remotePath.contains('.webdav-upload-')) {
          throw StateError('Hidden staging names are not supported');
        }
        remote[remotePath] = await File(localPath).readAsBytes();
      });

      final updates = await _provider(client)
          .write('/docs/movie.bin', Stream.value(<int>[1, 2, 3, 4, 5, 6, 7]))
          .toList();

      expect(updates.last.state, TransferState.completed);
      expect(remote['/docs/movie.bin.part0001'], [1, 2, 3, 4]);
      expect(remote['/docs/movie.bin.part0002'], [5, 6, 7]);
      expect(remote, contains('/docs/birlestir.sh'));
      expect(remote, contains('/docs/birlestir.ps1'));
      expect(remote, contains('/docs/birlestir_README.txt'));
    },
  );

  test('writes a prepared multipart sibling directly', () async {
    final client = _MockWebdavClient();
    final remote = <String, List<int>>{};
    _configureRemote(client, remote);
    when(
      () => client.writeFromFile(
        any(),
        any(),
        cancelToken: any(named: 'cancelToken'),
      ),
    ).thenAnswer((invocation) async {
      final localPath = invocation.positionalArguments[0] as String;
      final remotePath = invocation.positionalArguments[1] as String;
      if (remotePath.contains('.webdav-upload-')) {
        throw StateError('Hidden staging names are not supported');
      }
      remote[remotePath] = await File(localPath).readAsBytes();
    });

    final updates = await _provider(client)
        .write('/docs/movie.bin.part0001', Stream.value(<int>[1, 2, 3, 4]))
        .toList();

    expect(updates.last.state, TransferState.completed);
    expect(remote, {
      '/docs/movie.bin.part0001': [1, 2, 3, 4],
    });
  });

  test('honors cancellation before uploading a staged part', () async {
    final client = _MockWebdavClient();
    when(
      () => client.writeFromFile(
        any(),
        any(),
        cancelToken: any(named: 'cancelToken'),
      ),
    ).thenAnswer((_) async {});
    final token = CancelToken()..cancel();

    final updates = await _provider(client)
        .write(
          '/docs/cancelled.bin',
          Stream.value(<int>[1, 2, 3]),
          cancelToken: token,
        )
        .toList();

    expect(updates.last.state, TransferState.cancelled);
    verifyNever(
      () => client.writeFromFile(
        any(),
        any(),
        cancelToken: any(named: 'cancelToken'),
      ),
    );
  });

  test('cancellation during local staging preparation stops transfer before remote PUT', () async {
    final client = _MockWebdavClient();
    final token = CancelToken();
    final controller = StreamController<List<int>>();

    final updatesFuture = _provider(client)
        .write('/docs/prep_cancel.bin', controller.stream, cancelToken: token)
        .toList();

    controller.add([1, 2, 3]);
    await Future<void>.delayed(Duration.zero);

    token.cancel();
    controller.add([4, 5, 6]);
    await controller.close();

    final updates = await updatesFuture;
    expect(updates.last.state, TransferState.cancelled);
    verifyNever(
      () => client.writeFromFile(
        any(),
        any(),
        cancelToken: any(named: 'cancelToken'),
      ),
    );
  });

  test('cancelled transfer terminates permanently and does not resume or restart', () async {
    final client = _MockWebdavClient();
    final remote = <String, List<int>>{};
    _configureRemote(client, remote);
    final token = CancelToken();

    var putCalled = 0;
    when(
      () => client.writeFromFile(any(), any(), cancelToken: any(named: 'cancelToken')),
    ).thenAnswer((invocation) async {
      putCalled++;
      token.cancel();
      throw dio.DioException(
        requestOptions: dio.RequestOptions(path: '/'),
        type: dio.DioExceptionType.cancel,
      );
    });

    final updates = await _provider(client)
        .write('/docs/no_restart.bin', Stream.value([1, 2, 3]), cancelToken: token)
        .toList();

    expect(updates.last.state, TransferState.cancelled);
    expect(putCalled, 1);

    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(putCalled, 1);
    expect(remote.keys.where((p) => p.contains('.webdav-upload-')), isEmpty);
  });

  test('cleans a staged file after a connection loss', () async {
    final client = _MockWebdavClient();
    final remote = <String, List<int>>{};
    _configureRemote(client, remote);
    when(
      () => client.writeFromFile(
        any(),
        any(),
        cancelToken: any(named: 'cancelToken'),
      ),
    ).thenAnswer((invocation) async {
      final localPath = invocation.positionalArguments[0] as String;
      final remotePath = invocation.positionalArguments[1] as String;
      remote[remotePath] = await File(localPath).readAsBytes();
      throw const SocketException('connection lost');
    });

    final updates = await _provider(
      client,
    ).write('/docs/lost.bin', Stream.value(<int>[1, 2, 3])).toList();

    expect(updates.last.state, TransferState.failed);
    expect(updates.last.error, contains('bağlantı kesildi'));
    expect(
      remote.keys.where((path) => path.contains('.webdav-upload-')),
      isEmpty,
    );
  });

  test('cancels an active first PUT and cleans its staging path', () async {
    final client = _MockWebdavClient();
    final remote = <String, List<int>>{};
    final putStarted = Completer<dio.CancelToken>();
    _configureRemote(client, remote);
    when(
      () => client.writeFromFile(
        any(),
        any(),
        cancelToken: any(named: 'cancelToken'),
      ),
    ).thenAnswer((invocation) async {
      final localPath = invocation.positionalArguments[0] as String;
      final remotePath = invocation.positionalArguments[1] as String;
      final requestToken =
          invocation.namedArguments[#cancelToken] as dio.CancelToken;
      remote[remotePath] = await File(localPath).readAsBytes();
      putStarted.complete(requestToken);
      await requestToken.whenCancel;
      throw dio.DioException(
        requestOptions: dio.RequestOptions(path: remotePath),
        type: dio.DioExceptionType.cancel,
      );
    });
    final token = CancelToken();
    final updatesFuture = _provider(client)
        .write(
          '/docs/cancelled.bin',
          Stream.value(<int>[1, 2, 3]),
          cancelToken: token,
        )
        .toList();

    final requestToken = await putStarted.future;
    token.cancel();
    final updates = await updatesFuture;

    expect(requestToken.isCancelled, isTrue);
    expect(updates.last.state, TransferState.cancelled);
    expect(
      remote.keys.where((path) => path.contains('.webdav-upload-')),
      isEmpty,
    );
  });

  test('cancellation between parts does not start the next PUT', () async {
    final client = _MockWebdavClient();
    final remote = <String, List<int>>{};
    final token = CancelToken();
    var putCount = 0;
    _configureRemote(client, remote);
    when(
      () => client.writeFromFile(
        any(),
        any(),
        cancelToken: any(named: 'cancelToken'),
      ),
    ).thenAnswer((invocation) async {
      putCount++;
      final localPath = invocation.positionalArguments[0] as String;
      final remotePath = invocation.positionalArguments[1] as String;
      remote[remotePath] = await File(localPath).readAsBytes();
      if (putCount == 1) token.cancel();
    });

    final updates = await _provider(client)
        .write(
          '/docs/movie.bin',
          Stream.value(<int>[1, 2, 3, 4, 5]),
          cancelToken: token,
        )
        .toList();

    expect(updates.last.state, TransferState.cancelled);
    expect(putCount, 1);
    expect(
      remote.keys.where((path) => path.contains('.webdav-upload-')),
      isEmpty,
    );
  });

  test(
    'cancellation before publishing keeps the previous target unchanged',
    () async {
      final client = _MockWebdavClient();
      final remote = <String, List<int>>{
        '/docs/report.bin': [9, 9, 9],
      };
      final token = CancelToken();
      _configureRemote(client, remote);
      final updates = <TransferProgress>[];

      await for (final update in _provider(client).write(
        '/docs/report.bin',
        Stream.value(<int>[1, 2, 3]),
        cancelToken: token,
      )) {
        updates.add(update);
        if (update.currentFile?.name == 'WebDAV değişiklikleri yayınlanıyor') {
          token.cancel();
        }
      }

      expect(updates.last.state, TransferState.cancelled);
      expect(remote['/docs/report.bin'], [9, 9, 9]);
      verifyNever(() => client.rename(any(), any(), any()));
      expect(
        remote.keys.where((path) => path.contains('.webdav-upload-')),
        isEmpty,
      );
    },
  );

  test(
    'cleanup failure does not turn cancellation into a failed transfer',
    () async {
      final client = _MockWebdavClient();
      final remote = <String, List<int>>{
        '/docs/report.bin': [9, 9, 9],
      };
      final token = CancelToken();
      _configureRemote(client, remote);
      when(() => client.remove(any())).thenAnswer((invocation) async {
        final path = invocation.positionalArguments[0] as String;
        if (path.contains('.webdav-upload-')) {
          throw StateError('cleanup failed');
        }
        remote.remove(path);
      });
      final updates = <TransferProgress>[];

      await for (final update in _provider(client).write(
        '/docs/report.bin',
        Stream.value(<int>[1, 2, 3]),
        cancelToken: token,
      )) {
        updates.add(update);
        if (update.currentFile?.name == 'WebDAV değişiklikleri yayınlanıyor') {
          token.cancel();
        }
      }

      expect(updates.last.state, TransferState.cancelled);
      expect(remote['/docs/report.bin'], [9, 9, 9]);
      expect(
        remote.keys.where((path) => path.contains('.webdav-upload-')),
        isNotEmpty,
      );
    },
  );

  test('replaces stale multipart tails when overwriting a file', () async {
    final client = _MockWebdavClient();
    final remote = <String, List<int>>{
      '/docs/movie.bin.part0001': [9, 9, 9, 9],
      '/docs/movie.bin.part0002': [8, 8, 8, 8],
      '/docs/movie.bin.part0003': [7],
    };
    _configureRemote(client, remote);

    final updates = await _provider(client)
        .write('/docs/movie.bin', Stream.value(<int>[1, 2, 3, 4, 5, 6, 7]))
        .toList();

    expect(updates.last.state, TransferState.completed);
    expect(
      remote.keys,
      containsAll(['/docs/movie.bin.part0001', '/docs/movie.bin.part0002']),
    );
    expect(remote.keys, isNot(contains('/docs/movie.bin.part0003')));
    expect(remote['/docs/movie.bin.part0001'], [1, 2, 3, 4]);
    expect(remote['/docs/movie.bin.part0002'], [5, 6, 7]);
  });

  test(
    'copy reassembles ordered siblings, including a .part0001 source path',
    () async {
      final client = _MockWebdavClient();
      final remote = <String, List<int>>{
        '/docs/archive.bin.part0002': [5, 6],
        '/docs/archive.bin.part0001': [1, 2, 3, 4],
      };
      when(() => client.readDir(any())).thenAnswer((invocation) async {
        final parent = invocation.positionalArguments[0] as String;
        return remote.entries
            .where(
              (entry) =>
                  entry.key.substring(0, entry.key.lastIndexOf('/')) == parent,
            )
            .map((entry) => _remoteFile(entry.key, entry.value.length))
            .toList();
      });
      when(
        () => client.read2File(
          any(),
          any(),
          cancelToken: any(named: 'cancelToken'),
        ),
      ).thenAnswer((invocation) async {
        final remotePath = invocation.positionalArguments[0] as String;
        final localPath = invocation.positionalArguments[1] as String;
        await File(localPath).writeAsBytes(remote[remotePath]!);
      });

      final destination = _RecordingProvider();
      final updates = await _provider(
        client,
      ).copy('/docs/archive.bin.part0001', destination, '/copied.bin').toList();

      expect(updates.last.state, TransferState.completed);
      expect(destination.lastBytes, [1, 2, 3, 4, 5, 6]);
      verify(
        () => client.read2File(
          '/docs/archive.bin.part0001',
          any(),
          cancelToken: any(named: 'cancelToken'),
        ),
      ).called(1);
      verify(
        () => client.read2File(
          '/docs/archive.bin.part0002',
          any(),
          cancelToken: any(named: 'cancelToken'),
        ),
      ).called(1);
    },
  );

  test('uses POSIX paths even when running on Windows', () {
    final provider = _provider(_MockWebdavClient());

    expect(
      provider.normalizePath(r'\share\folder\file.tar.gz'),
      '/share/folder/file.tar.gz',
    );
    expect(
      provider.joinPath(r'\share\folder', 'file.tar.gz'),
      '/share/folder/file.tar.gz',
    );
    expect(provider.dirname(r'\share\folder\file.tar.gz'), '/share/folder');
    expect(provider.basename(r'\share\folder\file.tar.gz'), 'file.tar.gz');
  });

  test('stats multipart siblings as one logical remote file', () async {
    final client = _MockWebdavClient();
    _configureRemote(client, <String, List<int>>{
      '/share/archive.tar.gz.part0001': [1, 2, 3, 4],
      '/share/archive.tar.gz.part0002': [5, 6],
    });

    final entry = await _provider(client).stat(r'\share\archive.tar.gz');

    expect(entry.path, '/share/archive.tar.gz');
    expect(entry.size, 6);
    expect(entry.isDirectory, isFalse);
  });
}
