// A folder copy to WebDAV stopped with "HTTP 423": webdav_client sends a
// MKCOL for the file's folder before every PUT, and the server answered
// 423 Locked while another upload held that folder. A lock is temporary, so
// the upload waits briefly and tries again; it fails only when the folder
// stays locked, and then says so plainly.
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webdav_client/webdav_client.dart' as dav;

import '../../support/fake_webdav_server.dart';

void main() {
  Future<(FakeWebdavServer, WebdavProvider)> start(int lockedMkcols) async {
    final server = FakeWebdavServer(lockedMkcols: lockedMkcols);
    final client = dav.newClient(await server.start());
    addTearDown(() async {
      client.c.close(force: true);
      await server.stop();
    });
    final provider = WebdavProvider.withClient(
      profile: ConnectionProfile(type: ConnectionType.webdav, name: 'wire'),
      password: null,
      client: client,
      splittingEnabled: false,
      lockedRetryDelays: const [
        Duration(milliseconds: 1),
        Duration(milliseconds: 1),
        Duration(milliseconds: 1),
      ],
    );
    return (server, provider);
  }

  Future<TransferProgress> upload(WebdavProvider provider) => provider
      .write('/klasor/a.bin', Stream.value(List<int>.filled(64, 7)))
      .last;

  test('a folder locked for a moment does not stop the upload', () async {
    final (server, provider) = await start(2);

    final result = await upload(provider);

    expect(result.state, TransferState.completed, reason: result.error);
    expect(server.files['/klasor/a.bin'], hasLength(64));
  });

  test('a folder that stays locked fails with a plain message', () async {
    final (server, provider) = await start(100);

    final result = await upload(provider);

    expect(result.state, TransferState.failed);
    expect(result.error, contains('kilitli'));
    expect(
      server.count('MKCOL'),
      4,
      reason: 'the first try and three retries, then it gives up',
    );
  });
}
