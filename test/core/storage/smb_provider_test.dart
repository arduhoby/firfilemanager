import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/smb_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smb_connect/smb_connect.dart';
import 'package:smb_connect/src/configuration.dart';
import 'package:smb_connect/src/connect/common/common_server_message_block_request.dart';
import 'package:smb_connect/src/connect/common/common_server_message_block_response.dart';
import 'package:smb_connect/src/connect/impl/smb2/create/smb2_close_request.dart';
import 'package:smb_connect/src/connect/impl/smb2/create/smb2_close_response.dart';
import 'package:smb_connect/src/connect/impl/smb2/io/smb2_read_request.dart';
import 'package:smb_connect/src/connect/impl/smb2/io/smb2_read_response.dart';
import 'package:smb_connect/src/connect/impl/smb2/io/smb2_write_request.dart';
import 'package:smb_connect/src/connect/impl/smb2/io/smb2_write_response.dart';
import 'package:smb_connect/src/connect/impl/smb2/smb2_stream_consumer.dart';
import 'package:smb_connect/src/connect/smb_file_stream.dart';
import 'package:smb_connect/src/connect/smb_random_access_file.dart';
import 'package:smb_connect/src/connect/smb_session.dart';
import 'package:smb_connect/src/connect/smb_transport.dart';
import 'package:smb_connect/src/connect/smb_tree.dart';
import 'package:smb_connect/src/exceptions.dart';
import 'package:smb_connect/src/smb/request_param.dart';

class _MockSmbConnect extends Mock implements SmbConnect {}

class _MockSmbTree extends Mock implements SmbTree {}

class _MockConfiguration extends Mock implements Configuration {}

class _MockSmbSession extends Mock implements SmbSession {}

class _TestSmbTree extends SmbTree {
  _TestSmbTree(SmbTransport transport, SmbSession session)
    : super(transport, session, 'share', null);

  @override
  Future<void> setup() async {}

  @override
  Future close() async {}
}

class _TestSmb2Transport extends SmbTransport {
  _TestSmb2Transport(Configuration config, {this.shortWrite = false})
    : super(config, 'test');

  final bool shortWrite;
  final completedReadOffsets = <int>[];

  @override
  bool isSMB2() => true;

  @override
  Future<T> sendrecvPipelined<T extends CommonServerMessageBlockResponse>(
    CommonServerMessageBlockRequest request, {
    CommonServerMessageBlockResponse? response,
    Set<RequestParam>? params,
  }) async {
    if (request is Smb2ReadRequest) {
      if (request.offset == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      request.outputBuffer.fillRange(
        0,
        request.readLength,
        request.offset ~/ request.readLength,
      );
      completedReadOffsets.add(request.offset);
      return (Smb2ReadResponse(config, request.outputBuffer, 0)
            ..dataLength = request.readLength)
          as T;
    }
    if (request is Smb2WriteRequest) {
      return (Smb2WriteResponse(config)
            ..count = shortWrite ? request.dataLength - 1 : request.dataLength)
          as T;
    }
    throw UnimplementedError('Unexpected pipelined request: $request');
  }

  @override
  Future<T> sendrecv<T extends CommonServerMessageBlockResponse>(
    CommonServerMessageBlockRequest request, {
    CommonServerMessageBlockResponse? response,
    Set<RequestParam>? params,
  }) async {
    if (request is Smb2CloseRequest) {
      return Smb2CloseResponse(config, Uint8List(16), '') as T;
    }
    throw UnimplementedError('Unexpected request: $request');
  }
}

class _ShortReadController extends SmbRandomAccessFileController {
  _ShortReadController(SmbFile file, SmbTree tree, this.data)
    : super(file, tree, FileMode.read);
  final Uint8List data;

  @override
  Future<void> close() async {}

  @override
  Future<int?> open() async => file.size;

  @override
  Future<int> read(Uint8List buffer, int offset, int length) async {
    if (offset >= data.length) return -1;
    final count = (data.length - offset).clamp(0, length);
    buffer.setRange(0, count, data, offset);
    return count;
  }

  @override
  Future<int> write(
    List<int> buffer,
    int position,
    int offset,
    int length,
  ) async => throw UnimplementedError();
}

class _OpaqueSmbError extends Error {
  _OpaqueSmbError(this.message);

  final String message;
}

SmbFile _file(String path) => SmbFile(path, path, 'share', 0, 0, 0, 0, 0, true);
SmbFile _sizedFile(String path, int size) =>
    SmbFile(path, path, 'share', 0, 0, 0, 0, size, true);
void main() {
  setUpAll(() {
    registerFallbackValue(SmbFile.notExists('', '', 'share'));
  });

  test(
    'serializes directory listings before disconnecting the client',
    () async {
      final client = _MockSmbConnect();
      final firstListingGate = Completer<void>();
      var activeListings = 0;
      var maximumConcurrentListings = 0;
      var listingCalls = 0;

      when(() => client.listShares()).thenAnswer((_) async {
        listingCalls++;
        activeListings++;
        if (activeListings > maximumConcurrentListings) {
          maximumConcurrentListings = activeListings;
        }
        if (listingCalls == 1) await firstListingGate.future;
        activeListings--;
        return <SmbFile>[];
      });
      when(() => client.close()).thenAnswer((_) async {});

      final provider = SmbProvider.withClient(
        profile: ConnectionProfile(type: ConnectionType.smb, name: 'Test SMB'),
        password: null,
        client: client,
      );

      final firstListing = provider.list('/');
      await Future<void>.delayed(Duration.zero);
      final secondListing = provider.list('/');
      final disconnect = provider.disconnect();
      await Future<void>.delayed(Duration.zero);

      expect(listingCalls, 1);
      verifyNever(() => client.close());

      firstListingGate.complete();
      await Future.wait([firstListing, secondListing]);
      await disconnect;

      expect(listingCalls, 2);
      expect(maximumConcurrentListings, 1);
      verify(() => client.close()).called(1);
    },
  );

  test('reads SMB files in 64 KiB transfer chunks', () async {
    final client = _MockSmbConnect();
    final temporary = await Directory.systemTemp.createTemp('fir-smb-read-');
    addTearDown(() => temporary.delete(recursive: true));
    final payload = File('${temporary.path}/payload');
    await payload.writeAsBytes(List<int>.filled(70 * 1024, 7));
    final remoteFile = _sizedFile('/share/payload.bin', 70 * 1024);

    when(
      () => client.file('/share/payload.bin'),
    ).thenAnswer((_) async => remoteFile);
    when(
      () => client.openRead(remoteFile),
    ).thenAnswer((_) async => payload.openRead().map(Uint8List.fromList));

    final provider = SmbProvider.withClient(
      profile: ConnectionProfile(type: ConnectionType.smb, name: 'Test SMB'),
      password: null,
      client: client,
    );

    final updates = await provider.read('/share/payload.bin').toList();

    expect(
      updates
          .where((update) => update.state == TransferState.inProgress)
          .map((update) => update.bytesTransferred),
      [0, 64 * 1024, 70 * 1024],
    );
    expect(updates.last.bytesTransferred, 70 * 1024);
    verifyNever(() => client.open(remoteFile));
  });

  test('stops an SMB random-access read at an early EOF', () async {
    final remoteFile = _sizedFile('/share/truncated.bin', 10);
    final handle = SmbRandomAccessFile(
      remoteFile,
      _ShortReadController(
        remoteFile,
        _MockSmbTree(),
        Uint8List.fromList([1, 2, 3]),
      ),
    );
    addTearDown(handle.close);

    expect(await handle.read(10), Uint8List.fromList([1, 2, 3]));
    expect(await handle.readByte(), -1);
  });

  test('reuses SMB transport buffers without exceeding its pool capacity', () {
    final cache = BufferCacheImpl(8, 1);
    final first = cache.getBuffer();
    final second = cache.getBuffer();

    cache.releaseBuffer(first);
    cache.releaseBuffer(second);

    expect(identical(cache.getBuffer(), first), isTrue);
    expect(cache.getBuffer(), hasLength(8));
  });

  test('delivers out-of-order SMB2 read responses in offset order', () async {
    final config = _MockConfiguration();
    final transport = _TestSmb2Transport(config);
    final tree = _TestSmbTree(transport, _MockSmbSession());
    final file = _sizedFile('/share/pipelined.bin', 4 * 64936);

    final chunks = await smbOpenRead(
      file,
      tree,
      Uint8List(16),
      0,
      0,
    ).toList();

    expect(transport.completedReadOffsets.first, isNot(0));
    expect(chunks.map((chunk) => chunk.first), [0, 1, 2, 3]);
  });

  test('rejects a short SMB2 write response', () async {
    final config = _MockConfiguration();
    final transport = _TestSmb2Transport(config, shortWrite: true);
    final tree = _TestSmbTree(transport, _MockSmbSession());
    final consumer = Smb2StreamConsumer(
      _file('/share/short-write.bin'),
      tree,
      Uint8List(16),
      0,
    );

    await expectLater(
      consumer.writeToFile(Uint8List(64936)),
      throwsA(isA<SmbException>()),
    );
  });

  test('reports an SMB source that ends before its advertised size', () async {
    final client = _MockSmbConnect();
    final temporary = await Directory.systemTemp.createTemp('fir-smb-short-');
    addTearDown(() => temporary.delete(recursive: true));
    final payload = File('${temporary.path}/payload');
    await payload.writeAsBytes([1, 2, 3]);
    final remoteFile = _sizedFile('/share/truncated.bin', 10);

    when(
      () => client.file('/share/truncated.bin'),
    ).thenAnswer((_) async => remoteFile);
    when(
      () => client.openRead(remoteFile),
    ).thenAnswer((_) async => payload.openRead().map(Uint8List.fromList));

    final provider = SmbProvider.withClient(
      profile: ConnectionProfile(type: ConnectionType.smb, name: 'Test SMB'),
      password: null,
      client: client,
    );

    final updates = await provider.read('/share/truncated.bin').toList();

    expect(updates.last.state, TransferState.failed);
    expect(updates.last.error, contains('SMB source ended at 3 bytes'));
  });

  test(
    'replaces an existing SMB file through staging and backup names',
    () async {
      final client = _MockSmbConnect();
      final temporary = await Directory.systemTemp.createTemp('fir-smb-write-');
      addTearDown(() => temporary.delete(recursive: true));
      final files = <String, SmbFile>{
        '/share/report.txt': _file('/share/report.txt'),
      };

      when(() => client.file(any())).thenAnswer((invocation) async {
        final path = invocation.positionalArguments.single as String;
        return files[path] ?? SmbFile.notExists(path, path, 'share');
      });
      when(() => client.createFile(any())).thenAnswer((invocation) async {
        final path = invocation.positionalArguments.single as String;
        final file = _file(path);
        files[path] = file;
        return file;
      });
      when(
        () => client.openWrite(any()),
      ).thenAnswer((_) async => File('${temporary.path}/payload').openWrite());
      when(() => client.rename(any(), any())).thenAnswer((invocation) async {
        final source = invocation.positionalArguments[0] as SmbFile;
        final destination = invocation.positionalArguments[1] as String;
        files.remove(source.path);
        final renamed = _file(destination);
        files[destination] = renamed;
        return renamed;
      });
      when(() => client.delete(any())).thenAnswer((invocation) async {
        final file = invocation.positionalArguments.single as SmbFile;
        files.remove(file.path);
        return file;
      });
      final provider = SmbProvider.withClient(
        profile: ConnectionProfile(type: ConnectionType.smb, name: 'Test SMB'),
        password: null,
        client: client,
      );

      final updates = await provider
          .write('/share/report.txt', Stream.value([1, 2, 3]))
          .toList();

      expect(updates.last.state.name, 'completed');
      expect(files.containsKey('/share/report.txt'), isTrue);
      expect(files.keys.where((path) => path.contains('.fir-part-')), isEmpty);
      expect(
        files.keys.where((path) => path.contains('.fir-backup-')),
        isEmpty,
      );
      verifyNever(() => client.createFile('/share/report.txt'));
      verify(
        () => client.createFile(any(that: contains('.fir-part-'))),
      ).called(1);
      verify(
        () => client.rename(any(), any(that: contains('.fir-backup-'))),
      ).called(1);
      verify(() => client.rename(any(), '/share/report.txt')).called(1);
    },
  );
  test('writes new SMB files directly without staging rename', () async {
    final client = _MockSmbConnect();
    final temporary = await Directory.systemTemp.createTemp('fir-smb-new-');
    addTearDown(() => temporary.delete(recursive: true));
    final files = <String, SmbFile>{};

    when(() => client.file(any())).thenAnswer((invocation) async {
      final path = invocation.positionalArguments.single as String;
      return files[path] ?? SmbFile.notExists(path, path, 'share');
    });
    when(() => client.createFile(any())).thenAnswer((invocation) async {
      final path = invocation.positionalArguments.single as String;
      final file = _file(path);
      files[path] = file;
      return file;
    });
    when(
      () => client.openWrite(any()),
    ).thenAnswer((_) async => File('${temporary.path}/payload').openWrite());

    final provider = SmbProvider.withClient(
      profile: ConnectionProfile(type: ConnectionType.smb, name: 'Test SMB'),
      password: null,
      client: client,
    );

    final updates = await provider
        .write('/share/new.txt', Stream.value([1, 2, 3]))
        .toList();

    expect(updates.last.state, TransferState.completed);
    verify(() => client.createFile('/share/new.txt')).called(1);
    verifyNever(() => client.rename(any(), any()));
  });

  test('mkdir treats an existing SMB directory as success', () async {
    final client = _MockSmbConnect();
    when(() => client.file('/share/folder')).thenAnswer(
      (_) async =>
          SmbFile('/share/folder', '/folder', 'share', 0, 0, 0, 0x10, 0, true),
    );
    final provider = SmbProvider.withClient(
      profile: ConnectionProfile(type: ConnectionType.smb, name: 'Test SMB'),
      password: null,
      client: client,
    );

    await provider.mkdir(r'\share\folder');

    verifyNever(() => client.createFolder(any()));
  });

  test('mkdir exposes the SMB status instead of an opaque instance', () async {
    final client = _MockSmbConnect();
    when(() => client.file('/share/private')).thenAnswer(
      (_) async => SmbFile.notExists('/share/private', '/private', 'share'),
    );
    when(
      () => client.createFolder('/share/private'),
    ).thenThrow(_OpaqueSmbError('NT_STATUS_ACCESS_DENIED'));
    final provider = SmbProvider.withClient(
      profile: ConnectionProfile(type: ConnectionType.smb, name: 'Test SMB'),
      password: null,
      client: client,
    );

    await expectLater(
      provider.mkdir('/share/private'),
      throwsA(
        isA<StorageException>()
            .having(
              (error) => error.code,
              'code',
              StorageException.accessDenied,
            )
            .having(
              (error) => error.message,
              'message',
              contains('NT_STATUS_ACCESS_DENIED'),
            ),
      ),
    );
  });

  test('exists preserves SMB access failure and its status message', () async {
    final client = _MockSmbConnect();
    when(
      () => client.file('/share/private'),
    ).thenThrow(_OpaqueSmbError('NT_STATUS_ACCESS_DENIED'));
    final provider = SmbProvider.withClient(
      profile: ConnectionProfile(type: ConnectionType.smb, name: 'Test SMB'),
      password: null,
      client: client,
    );

    await expectLater(
      provider.exists('/share/private'),
      throwsA(
        isA<StorageException>()
            .having(
              (error) => error.code,
              'code',
              StorageException.accessDenied,
            )
            .having(
              (error) => error.message,
              'message',
              contains('NT_STATUS_ACCESS_DENIED'),
            ),
      ),
    );
  });

  test('exists returns false only for an SMB not-found status', () async {
    final client = _MockSmbConnect();
    when(
      () => client.file('/share/missing'),
    ).thenThrow(_OpaqueSmbError('NT_STATUS_OBJECT_NAME_NOT_FOUND'));
    final provider = SmbProvider.withClient(
      profile: ConnectionProfile(type: ConnectionType.smb, name: 'Test SMB'),
      password: null,
      client: client,
    );

    expect(await provider.exists('/share/missing'), isFalse);
  });
}
