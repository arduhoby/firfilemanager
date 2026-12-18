// In-process WebDAV server for tests: real HTTP and webdav_client, with
// files kept in memory. It can reject MOVE like Cloudflare-backed servers.
import 'dart:convert';
import 'dart:io';

class FakeWebdavServer {
  FakeWebdavServer({
    this.acceptMove = true,
    this.mkcolStatus = 201,
    this.lockedMkcols = 0,
    this.lockedPuts = 0,
  });

  final bool acceptMove;

  /// The answer to every MKCOL (folder creation), e.g. 409 when the parent
  /// folder is missing.
  final int mkcolStatus;

  /// How many MKCOLs are answered 423 Locked first, as a server does while
  /// another request holds the folder.
  int lockedMkcols;

  /// How many PUTs are answered 423 Locked first.
  int lockedPuts;
  final files = <String, List<int>>{};

  /// Folders made with MKCOL, without a trailing slash.
  final folders = <String>{};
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
          if (lockedPuts > 0) {
            lockedPuts--;
            request.response.statusCode = 423;
            break;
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
          if (lockedMkcols > 0) {
            lockedMkcols--;
            request.response.statusCode = 423;
          } else {
            request.response.statusCode = mkcolStatus;
            if (mkcolStatus == 201) {
              folders.add(path.replaceAll(RegExp(r'/+$'), ''));
            }
          }
        case 'HEAD':
          final body = files[path];
          if (body == null) {
            request.response.statusCode = 404;
          } else {
            request.response.statusCode = 200;
            request.response.contentLength = body.length;
          }
        case 'DELETE':
          files.remove(path);
          request.response.statusCode = 204;
        case 'PROPFIND':
          final isRoot = path == '/' || path.isEmpty;
          final folder = path.replaceAll(RegExp(r'/+$'), '');
          final isFolder = isRoot || folders.contains(folder);
          if (!isFolder && !files.containsKey(path)) {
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
          if (isFolder) {
            request.response.write(
              '<d:response><d:href>${htmlEscape.convert(isRoot ? '/' : '$folder/')}</d:href><d:propstat><d:prop>'
              '<d:resourcetype><d:collection/></d:resourcetype></d:prop>'
              '<d:status>HTTP/1.1 200 OK</d:status></d:propstat></d:response>',
            );
          }
          for (final item in files.entries) {
            final listed =
                isRoot ||
                item.key == path ||
                (isFolder && item.key.startsWith('$folder/'));
            if (!listed) continue;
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
