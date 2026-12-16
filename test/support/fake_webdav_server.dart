// In-process WebDAV server for tests: real HTTP and webdav_client, with
// files kept in memory. It can reject MOVE like Cloudflare-backed servers.
import 'dart:convert';
import 'dart:io';

class FakeWebdavServer {
  FakeWebdavServer({this.acceptMove = true, this.mkcolStatus = 201});

  final bool acceptMove;

  /// The answer to every MKCOL (folder creation), e.g. 409 when the parent
  /// folder is missing.
  final int mkcolStatus;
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
        case 'MKCOL':
          request.response.statusCode = mkcolStatus;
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
