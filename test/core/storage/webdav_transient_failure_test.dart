// The engine retries a file only when the provider marks its failure as
// transient. A WebDAV server that cannot be reached is such a failure; a
// server that refuses the upload is not.
import 'dart:io';

import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webdav_client/webdav_client.dart' as dav;

import '../../support/fake_webdav_server.dart';

WebdavProvider _provider(String url) {
  final client = dav.newClient(url);
  addTearDown(() => client.c.close(force: true));
  return WebdavProvider.withClient(
    profile: ConnectionProfile(type: ConnectionType.webdav, name: 'wire'),
    password: null,
    client: client,
    splittingEnabled: false,
    lockedRetryDelays: const [],
  );
}

Future<TransferProgress> _upload(
  WebdavProvider provider, {
  String path = '/a.bin',
}) => provider.write(path, Stream.value(List<int>.filled(16, 1))).last;

void main() {
  test('an unreachable server is a transient failure', () async {
    // Bind and release a port so nothing listens on it.
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = socket.port;
    await socket.close();

    final result = await _upload(_provider('http://127.0.0.1:$port'));

    expect(result.state, TransferState.failed);
    expect(result.transient, isTrue);
  });

  test('a server that refuses the upload is not transient', () async {
    final server = FakeWebdavServer(mkcolStatus: 403);
    final url = await server.start();
    addTearDown(server.stop);

    final result = await _upload(_provider(url), path: '/klasor/a.bin');

    expect(result.state, TransferState.failed);
    expect(result.transient, isFalse);
  });
}
