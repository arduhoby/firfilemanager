import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/cloud/onedrive_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:oauth2/oauth2.dart' as oauth2;

/// OneDrive uploads used to buffer the whole file in memory and send it in one
/// PUT: the progress bar counted the buffering (fast, then frozen near the
/// end) while the real upload ran silently, and files over Graph's 250 MB
/// simple-upload limit could not be sent at all. These tests pin the upload
/// session behaviour that replaced it.
void main() {
  final savedSimpleLimit = OneDriveProvider.simpleUploadLimit;
  final savedChunkSize = OneDriveProvider.uploadChunkSize;

  setUp(() {
    OneDriveProvider.simpleUploadLimit = 1000;
    OneDriveProvider.uploadChunkSize = 327680; // 320 KiB, Graph's unit
  });

  tearDown(() {
    OneDriveProvider.simpleUploadLimit = savedSimpleLimit;
    OneDriveProvider.uploadChunkSize = savedChunkSize;
  });

  test('large file goes through an upload session in 320 KiB chunks', () async {
    final graph = _FakeGraph();
    final upload = _FakeUploadServer();
    final provider = await _connected(graph, upload);
    final data = _randomBytes(800000);

    final events = await provider
        .write('/Belgeler/arsiv.zip', _chunked(data, 7000))
        .toList();

    expect(events.last.state, TransferState.completed);
    expect(events.last.bytesTransferred, data.length);
    expect(graph.methods, ['POST']);
    expect(
      graph.urls.single,
      endsWith('/drive/root:/Belgeler/arsiv.zip:/createUploadSession'),
    );
    expect(jsonDecode(graph.bodies.single), {
      'item': {'@microsoft.graph.conflictBehavior': 'replace'},
    });
    expect(upload.contentRanges, [
      'bytes 0-327679/800000',
      'bytes 327680-655359/800000',
      'bytes 655360-799999/800000',
    ]);
    // The pre-authenticated upload URL must not carry the OAuth token.
    expect(upload.authorizationHeaders, everyElement(isNull));
    expect(upload.received, data);
  });

  test('progress never runs ahead of the bytes the server received', () async {
    final graph = _FakeGraph();
    final upload = _FakeUploadServer();
    final provider = await _connected(graph, upload);
    final data = _randomBytes(800000);

    var previous = 0;
    await for (final event in provider.write(
      '/arsiv.zip',
      _chunked(data, 7000),
    )) {
      if (event.state != TransferState.inProgress) continue;
      expect(event.bytesTransferred, greaterThanOrEqualTo(previous));
      // Allow one slice in flight between the progress event and delivery.
      expect(
        event.bytesTransferred,
        lessThanOrEqualTo(upload.received.length + 64 * 1024),
      );
      previous = event.bytesTransferred;
    }
    expect(previous, greaterThan(0));
  });

  test(
    'preparing and finishing are named stages without byte progress',
    () async {
      final graph = _FakeGraph();
      final upload = _FakeUploadServer();
      final provider = await _connected(graph, upload);

      final events = await provider
          .write('/arsiv.zip', _chunked(_randomBytes(800000), 7000))
          .toList();

      expect(events.first.stage, OneDriveProvider.preparingStageLabel);
      expect(events.first.phase, TransferPhase.preparing);
      expect(events.first.bytesTransferred, 0);
      final finishing = events.where(
        (event) => event.stage == OneDriveProvider.finishingStageLabel,
      );
      expect(finishing, isNotEmpty);
      expect(finishing.first.bytesTransferred, 800000);
      expect(finishing.map((event) => event.phase).toSet(), {
        TransferPhase.finishing,
      });
      expect(
        events
            .where((event) => event.stage == null)
            .map((event) => event.phase)
            .toSet(),
        {null},
        reason: 'byte progress is the transfer phase, left implicit',
      );
    },
  );

  test('cancel stops the upload and deletes the session', () async {
    final graph = _FakeGraph();
    final upload = _FakeUploadServer();
    final provider = await _connected(graph, upload);
    final token = CancelToken();
    upload.onChunkReceived = (count) {
      if (count == 1) token.cancel();
    };

    final events = await provider
        .write(
          '/arsiv.zip',
          _chunked(_randomBytes(800000), 7000),
          cancelToken: token,
        )
        .toList();

    expect(events.last.state, TransferState.cancelled);
    expect(upload.contentRanges.length, lessThanOrEqualTo(2));
    expect(upload.deletes, 1);
  });

  test('a rejected chunk fails the write and deletes the session', () async {
    final graph = _FakeGraph();
    final upload = _FakeUploadServer()..failChunk = 2;
    final provider = await _connected(graph, upload);

    final events = await provider
        .write('/arsiv.zip', _chunked(_randomBytes(800000), 7000))
        .toList();

    expect(events.last.state, TransferState.failed);
    expect(upload.deletes, 1);
  });

  test('small file keeps the single simple upload', () async {
    final graph = _FakeGraph();
    final upload = _FakeUploadServer();
    final provider = await _connected(graph, upload);
    final data = _randomBytes(900);

    final events = await provider
        .write('/kucuk.txt', _chunked(data, 100))
        .toList();

    expect(events.last.state, TransferState.completed);
    expect(graph.methods, ['PUT']);
    expect(graph.urls.single, endsWith('/drive/root:/kucuk.txt:/content'));
    expect(graph.putBodies.single, data);
    expect(upload.contentRanges, isEmpty);
  });
}

Future<OneDriveProvider> _connected(
  _FakeGraph graph,
  _FakeUploadServer upload,
) async {
  final provider = OneDriveProvider(
    ConnectionProfile(type: ConnectionType.onedrive, name: 'OneDrive'),
    clientId: '00000000-0000-0000-0000-000000000000',
    authorize: ({required grant, required scopes}) async =>
        oauth2.Client(oauth2.Credentials('access-token'), httpClient: graph),
    uploadClientFactory: () => upload,
  );
  await provider.connect();
  return provider;
}

Uint8List _randomBytes(int length) {
  final random = Random(7);
  return Uint8List.fromList(List.generate(length, (_) => random.nextInt(256)));
}

Stream<List<int>> _chunked(Uint8List data, int size) async* {
  for (var offset = 0; offset < data.length; offset += size) {
    yield data.sublist(offset, min(offset + size, data.length));
  }
}

/// Microsoft Graph: answers createUploadSession and simple content PUTs.
class _FakeGraph extends http.BaseClient {
  final methods = <String>[];
  final urls = <String>[];
  final bodies = <String>[];
  final putBodies = <List<int>>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final body = await request.finalize().toBytes();
    methods.add(request.method);
    urls.add(Uri.decodeFull(request.url.toString()));
    if (request.method == 'POST') {
      bodies.add(utf8.decode(body));
      return _json(200, {'uploadUrl': 'https://upload.example/session/1'});
    }
    putBodies.add(body);
    return _json(201, {'id': 'item'});
  }
}

/// The pre-authenticated upload URL: takes chunks, counting bytes as they
/// are consumed so tests can compare progress with what really arrived.
class _FakeUploadServer extends http.BaseClient {
  final received = <int>[];
  final contentRanges = <String>[];
  final authorizationHeaders = <String?>[];
  var deletes = 0;
  int? failChunk;
  void Function(int chunkCount)? onChunkReceived;
  var _closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.method == 'DELETE') {
      deletes++;
      return http.StreamedResponse(const Stream.empty(), 204);
    }
    if (_closed) throw http.ClientException('client closed');
    contentRanges.add(request.headers['Content-Range']!);
    authorizationHeaders.add(request.headers['Authorization']);
    await for (final slice in request.finalize()) {
      // Yield so the uploader runs between slices, as on a real socket.
      await Future<void>.delayed(Duration.zero);
      if (_closed) throw http.ClientException('client closed');
      received.addAll(slice);
    }
    final count = contentRanges.length;
    onChunkReceived?.call(count);
    if (count == failChunk) {
      return _json(500, {
        'error': {'code': 'generalException', 'message': 'boom'},
      });
    }
    final range = contentRanges.last;
    final end = int.parse(range.split('-')[1].split('/')[0]);
    final total = int.parse(range.split('/')[1]);
    if (end + 1 == total) return _json(201, {'id': 'item'});
    return _json(202, {
      'nextExpectedRanges': ['${end + 1}-'],
    });
  }

  @override
  void close() => _closed = true;
}

http.StreamedResponse _json(int status, Object body) => http.StreamedResponse(
  Stream.value(utf8.encode(jsonEncode(body))),
  status,
  headers: const {'content-type': 'application/json'},
);
