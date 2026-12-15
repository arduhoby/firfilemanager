// Faz 6b: some WebDAV servers (Cloudflare-backed ones) accept PUT but
// reject MOVE. The provider then re-uploads the staged file to its final
// name. Before this change it re-learned that for every file, so every new
// file crossed the wire twice. Now the rejection is remembered per provider
// instance and later NEW files are uploaded directly to their final name.
// An existing target is never overwritten directly.
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webdav_client/webdav_client.dart' as dav;

import '../../support/fake_webdav_server.dart';

void main() {
  late FakeWebdavServer server;
  late WebdavProvider provider;

  Future<void> startWith({required bool acceptMove}) async {
    server = FakeWebdavServer(acceptMove: acceptMove);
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

  Future<TransferProgress> upload(String path, int size) =>
      provider.write(path, Stream.value(List<int>.filled(size, 7))).last;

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
