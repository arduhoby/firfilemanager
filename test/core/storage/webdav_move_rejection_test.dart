// Faz 6b: some WebDAV servers (Cloudflare-backed ones) accept PUT but
// reject MOVE. The provider then re-uploads the staged file to its final
// name. Before this change it re-learned that for every file, so every new
// file crossed the wire twice. Now the rejection is remembered per provider
// instance and later NEW files are uploaded directly to their final name.
// An existing target is never overwritten directly.
import 'dart:convert';
import 'dart:io';

import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webdav_client/webdav_client.dart' as dav;

class _Server {
  _Server(this.acceptMove);

  final bool acceptMove;
  final files = <String, List<int>>{};
  final requests = <String>[];
  var putBytes = 0;
  late HttpServer _server;

  int count(String method) =>
      requests.where((request) => request.startsWith('$method ')).length;

  Future<String> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      final path = Uri.decodeFull(request.uri.path);
      requests.add('${request.method} $path');
      switch (request.method) {
        case 'PUT':
          final body = <int>[];
          await for (final bytes in request) {
            body.addAll(bytes);
          }
          putBytes += body.length;
          files[path] = body;
          request.response.statusCode = 201;
        case 'MOVE':
          if (!acceptMove) {
            request.response.statusCode = 403;
          } else {
            final destination = Uri.decodeFull(
              Uri.parse(request.headers.value('destination')!).path,
            );
            files[destination] = files.remove(path)!;
            request.response.statusCode = 201;
          }
        case 'DELETE':
          files.remove(path);
          request.response.statusCode = 204;
        case 'PROPFIND':
          final isRoot = path == '/' || path.isEmpty;
          if (!isRoot && !files.containsKey(path)) {
            request.response.statusCode = 404;
            break;
          }
          request.response.statusCode = 207;
          request.response.headers.contentType = ContentType(
            'application',
            'xml',
          );
          request.response.write(
            '<?xml version="1.0"?><d:multistatus xmlns:d="DAV:">',
          );
          if (isRoot) {
            request.response.write(
              '<d:response><d:href>/</d:href><d:propstat><d:prop>'
              '<d:resourcetype><d:collection/></d:resourcetype></d:prop>'
              '<d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>',
            );
          }
          for (final item in files.entries) {
            if (!isRoot && item.key != path) continue;
            request.response.write(
              '<d:response><d:href>${htmlEscape.convert(item.key)}</d:href>'
              '<d:propstat><d:prop><d:resourcetype/>'
              '<d:getcontentlength>${item.value.length}</d:getcontentlength>'
              '</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat>'
              '</d:response>',
            );
          }
          request.response.write('</d:multistatus>');
        default:
          request.response.statusCode = 200;
      }
      await request.response.close();
    });
    return 'http://127.0.0.1:${_server.port}';
  }

  Future<void> stop() => _server.close(force: true);
}

void main() {
  late _Server server;
  late WebdavProvider provider;

  Future<void> startWith({required bool acceptMove}) async {
    server = _Server(acceptMove);
    final client = dav.newClient(await server.start());
    provider = WebdavProvider.withClient(
      profile: ConnectionProfile(type: ConnectionType.webdav, name: 'wire'),
      password: null,
      client: client,
      splittingEnabled: false,
    );
    addTearDown(() async {
      client.c.close(force: true);
      await server.stop();
    });
  }

  Future<TransferProgress> upload(String path, int size) => provider
      .write(path, Stream.value(List<int>.filled(size, 7)))
      .last;

  test('a rejected MOVE is learned once: later new files go up once', () async {
    await startWith(acceptMove: false);

    for (final name in ['a', 'b', 'c']) {
      final result = await upload('/$name.bin', 1000);
      expect(result.state, TransferState.completed, reason: result.error);
      expect(server.files['/$name.bin'], hasLength(1000));
    }

    // First file: staged PUT, rejected MOVE, direct PUT. Then direct only.
    expect(server.count('MOVE'), 1);
    expect(server.putBytes, 4000);
    expect(
      server.files.keys.where((path) => path.contains('fir-')),
      isEmpty,
      reason: 'no staging leftovers',
    );
  });

  test('an existing target is not overwritten directly after a rejected '
      'MOVE', () async {
    await startWith(acceptMove: false);
    expect((await upload('/a.bin', 10)).state, TransferState.completed);
    server.files['/old.bin'] = List<int>.filled(5, 1);

    final result = await upload('/old.bin', 20);

    // Replacing needs MOVE for the backup; without it the old file stays.
    expect(result.state, TransferState.failed);
    expect(server.files['/old.bin'], List<int>.filled(5, 1));
  });

  test('a server that accepts MOVE keeps the staged upload', () async {
    await startWith(acceptMove: true);

    for (final name in ['a', 'b']) {
      expect((await upload('/$name.bin', 1000)).state, TransferState.completed);
    }

    expect(server.count('MOVE'), 2);
    expect(server.putBytes, 2000);
  });
}
