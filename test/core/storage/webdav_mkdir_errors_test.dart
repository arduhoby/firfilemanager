// A copy to WebDAV failed with "WebDAV mkdir failed: DioException [bad
// response]: null Error: Conflict" classified as a network error. A 409 on
// MKCOL means the parent folder is missing; the raw transport text must not
// reach the user, and each answer must map to its standard error code.
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:webdav_client/webdav_client.dart' as dav;

import '../../support/fake_webdav_server.dart';

void main() {
  Future<StorageException> mkdirFailure(int status) async {
    final server = FakeWebdavServer(mkcolStatus: status);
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
    try {
      await provider.mkdir('/eksik/yeni');
    } on StorageException catch (error) {
      return error;
    }
    fail('MKCOL $status must fail');
  }

  final cases = {
    409: StorageException.notFound,
    401: StorageException.accessDenied,
    403: StorageException.accessDenied,
    500: StorageException.networkError,
  };
  for (final MapEntry(key: status, value: code) in cases.entries) {
    test('MKCOL $status is $code, without raw transport text', () async {
      final error = await mkdirFailure(status);
      expect(error.code, code);
      expect(error.path, '/eksik/yeni');
      expect(error.message, isNot(contains('DioException')));
      expect(error.message, isNot(contains('bad response')));
    });
  }

  test('a missing parent folder is said plainly', () async {
    final error = await mkdirFailure(409);
    expect(error.message, contains('Üst klasör'));
  });

  for (final status in [201, 405]) {
    test('MKCOL $status succeeds (405: the folder already exists)', () async {
      final server = FakeWebdavServer(mkcolStatus: status);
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
      await provider.mkdir('/yeni');
      expect(server.count('MKCOL'), 1);
    });
  }
}
