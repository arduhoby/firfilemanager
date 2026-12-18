import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fir_file_manager/core/storage/manual_multipart_provider.dart';
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webdav_client/webdav_client.dart' as dav;

// Actual HTTP and webdav_client, rather than mocking writeFromFile.
void main() {
  test(
    '500 MiB crosses real HTTP as five 95 MiB parts and one 25 MiB part',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final sizes = <String, int>{};
      final requests = <String>[];
      final failures = <Object>[];
      final listener = server.listen((request) async {
        try {
          final path = request.uri.path;
          requests.add('${request.method} $path');
          switch (request.method) {
            case 'OPTIONS':
              request.response.statusCode = 200;
            case 'MKCOL':
              request.response.statusCode = 405;
            case 'PUT':
              var count = 0;
              await for (final bytes in request) {
                count += bytes.length;
                if (path.contains('.part')) {
                  if (bytes.any((byte) => byte != 37)) {
                    throw StateError('Payload bytes changed');
                  }
                }
              }
              if (count != request.contentLength) {
                throw StateError(
                  'Content-Length mismatch: $count / ${request.contentLength}',
                );
              }
              sizes[path] = count;
              request.response.statusCode = 201;
            case 'MOVE':
              final destination = Uri.parse(
                request.headers.value('destination')!,
              ).path;
              sizes[destination] = sizes.remove(path)!;
              request.response.statusCode = 201;
            case 'DELETE':
              sizes.remove(path);
              request.response.statusCode = 204;
            case 'PROPFIND':
              request.response.statusCode = 207;
              request.response.headers.contentType = ContentType(
                'application',
                'xml',
              );
              request.response.write(
                '<?xml version="1.0"?><d:multistatus xmlns:d="DAV:">',
              );
              request.response.write(
                '<d:response><d:href>/</d:href><d:propstat><d:prop><d:resourcetype><d:collection/></d:resourcetype></d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>',
              );
              for (final item in sizes.entries) {
                request.response.write(
                  '<d:response><d:href>${htmlEscape.convert(item.key)}</d:href>'
                  '<d:propstat><d:prop><d:resourcetype/><d:getcontentlength>${item.value}</d:getcontentlength>'
                  '</d:prop><d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>',
                );
              }
              request.response.write('</d:multistatus>');
            default:
              request.response.statusCode = 405;
          }
          await request.response.close();
        } catch (error) {
          failures.add(error);
          request.response.statusCode = 500;
          await request.response.close();
        }
      });
      final client = dav.newClient('http://127.0.0.1:${server.port}');
      addTearDown(() async {
        client.c.close(force: true);
        await server.close(force: true);
        await listener.cancel();
      });
      final provider = ManualMultipartProvider(
        delegate: WebdavProvider.withClient(
          profile: ConnectionProfile(type: ConnectionType.webdav, name: 'wire'),
          password: null,
          client: client,
          splittingEnabled: false,
        ),
        partSizeBytes: 95 * 1024 * 1024,
      );
      Stream<List<int>> source() async* {
        final block = Uint8List(64 * 1024)..fillRange(0, 64 * 1024, 37);
        for (var i = 0; i < 8000; i++) {
          yield block;
        }
      }

      final result = await provider.write('/file.zip', source()).last;
      expect(failures, isEmpty);
      expect(result.state, TransferState.completed, reason: result.error);
      expect(sizes['/file.zip.part0001'], 95 * 1024 * 1024);
      expect(sizes['/file.zip.part0006'], 25 * 1024 * 1024);
      expect(
        sizes.entries
            .where((e) => e.key.contains('.part'))
            .fold<int>(0, (n, e) => n + e.value),
        500 * 1024 * 1024,
      );
      expect(sizes, contains('/birlestir.sh'));
      expect(sizes, contains('/birlestir.ps1'));
      expect(sizes, contains('/birlestir_README.txt'));
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
