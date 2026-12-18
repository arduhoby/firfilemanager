// A copy of a big project folder to WebDAV showed an estimate of 23 hours:
// every uploaded file listed its whole parent folder twice (PROPFIND), so a
// crowded folder cost the square of its size. An upload now asks about its
// own file only (HEAD).
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webdav_client/webdav_client.dart' as dav;

import '../../support/fake_webdav_server.dart';

void main() {
  test('an upload into a crowded folder does not list the folder', () async {
    final server = FakeWebdavServer();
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
    );
    await provider.mkdir('/k');
    for (var i = 0; i < 20; i++) {
      await provider.write('/k/f$i.txt', Stream.value([1, 2, 3])).last;
    }
    final before = server.requests.length;

    final result = await provider
        .write('/k/son.txt', Stream.value([1, 2, 3]))
        .last;

    expect(result.state, TransferState.completed, reason: result.error);
    expect(server.files['/k/son.txt'], [1, 2, 3]);
    final requests = server.requests.sublist(before);
    expect(
      requests.where((request) => request.startsWith('PROPFIND ')),
      isEmpty,
      reason: '$requests',
    );
  });

  test('replacing a file still works without a listing', () async {
    final server = FakeWebdavServer();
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
    );
    await provider.write('/a.txt', Stream.value([1])).last;

    final result = await provider.write('/a.txt', Stream.value([2, 2])).last;

    expect(result.state, TransferState.completed, reason: result.error);
    expect(server.files['/a.txt'], [2, 2]);
  });

  test('a small upload into an existing folder needs four requests', () async {
    final server = FakeWebdavServer();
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
    );
    await provider.mkdir('/k');
    await provider.write('/k/ilk.txt', Stream.value([1])).last;
    final before = server.requests.length;

    final result = await provider
        .write('/k/son.txt', Stream.value([1, 2, 3]))
        .last;

    expect(result.state, TransferState.completed, reason: result.error);
    expect(server.files['/k/son.txt'], [1, 2, 3]);
    final requests = server.requests.sublist(before);
    expect(requests.map((request) => request.split(' ').first), [
      'PUT',
      'HEAD',
      'MOVE',
      'HEAD',
    ], reason: '$requests');
  });
}
