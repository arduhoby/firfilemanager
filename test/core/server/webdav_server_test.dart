import 'dart:convert';
import 'dart:io';

import 'package:fir_file_manager/core/server/webdav_server.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory root;
  late List<String> connectEvents;
  late WebDavServerInstance? server;

  setUp(() {
    root = Directory.systemTemp.createTempSync('ffm_webdav_');
    connectEvents = [];
    server = null;
  });

  tearDown(() async {
    await server?.stop();
    try {
      await root.delete(recursive: true);
    } catch (_) {}
  });

  WebDavServerInstance startServer({String user = '', String pass = ''}) {
    final instance = WebDavServerInstance(
      sharedRoot: root.path,
      port: 0,
      username: user,
      password: pass,
      onLog: (_) {},
      onClientConnection: (ip, connected) =>
          connectEvents.add('$ip:$connected'),
    );
    server = instance;
    return instance;
  }

  test('GET serves files with basic auth and OPTIONS/PROPFIND answer', () async {
    await File(p.join(root.path, 'hello.txt')).writeAsString('hello webdav');
    final instance = startServer(user: 'admin', pass: 'secret');
    await instance.start();

    final client = HttpClient();
    addTearDown(() => client.close(force: true));

    // Without credentials the middleware rejects with 401.
    final noAuth = await client
        .getUrl(Uri.parse('http://127.0.0.1:${instance.boundPort}/hello.txt'))
        .then((r) => r.close());
    expect(noAuth.statusCode, 401);
    await noAuth.drain<void>();
    expect(noAuth.headers.value('www-authenticate'), contains('Basic'));

    final credentials = base64Encode(utf8.encode('admin:secret'));
    final request = await client
        .getUrl(Uri.parse('http://127.0.0.1:${instance.boundPort}/hello.txt'));
    request.headers.set('Authorization', 'Basic $credentials');
    final response = await request.close();
    expect(response.statusCode, 200);
    final body = await response.transform(utf8.decoder).join();
    expect(body, 'hello webdav');
    expect(response.headers.value('content-length'), '12');

    // OPTIONS is a capability preflight and must answer without auth.
    final options = await client
        .openUrl('OPTIONS', Uri.parse('http://127.0.0.1:${instance.boundPort}/'))
        .then((r) => r.close());
    expect(options.statusCode, 200);
    expect(options.headers.value('dav'), contains('1'));
    await options.drain<void>();

    final propfindRequest = await client.openUrl(
      'PROPFIND',
      Uri.parse('http://127.0.0.1:${instance.boundPort}/'),
    );
    propfindRequest.headers.set('Authorization', 'Basic $credentials');
    final propfind = await propfindRequest.close();
    expect(propfind.statusCode, 207);
    final xml = await propfind.transform(utf8.decoder).join();
    expect(xml, contains('<d:multistatus'));
    expect(xml, contains('hello.txt'));
  });

  test('concurrent requests from one client report a single connection', () async {
    await File(p.join(root.path, 'blob.bin')).writeAsBytes(
      List<int>.generate(64 * 1024, (i) => i % 251),
    );
    final instance = startServer();
    await instance.start();

    final client = HttpClient();
    addTearDown(() => client.close(force: true));
    final uri = Uri.parse('http://127.0.0.1:${instance.boundPort}/blob.bin');

    await Future.wait(List.generate(3, (_) async {
      final request = await client.getUrl(uri);
      final response = await request.close();
      expect(response.statusCode, 200);
      await response.drain<void>();
    }));

    expect(connectEvents.where((e) => e.endsWith(':true')), hasLength(1));
    expect(connectEvents.where((e) => e.endsWith(':false')), hasLength(1));
    expect(connectEvents.every((e) => e.startsWith('127.0.0.1')), isTrue);
  });

  test('stop is idempotent', () async {
    final instance = startServer();
    await instance.start();
    await instance.stop();
    await instance.stop();
    expect(instance.boundPort, 0);
  });
}