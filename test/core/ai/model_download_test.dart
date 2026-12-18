import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:fir_file_manager/core/ai/model_download.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:flutter_test/flutter_test.dart';

/// Serves [bytes] at /model, honouring `Range: bytes=N-`.
class _ModelServer {
  _ModelServer(this.bytes);

  final Uint8List bytes;
  final List<String?> ranges = [];
  int status = HttpStatus.ok;
  bool ignoreRange = false;

  late HttpServer _server;

  Uri get url => Uri.parse('http://127.0.0.1:${_server.port}/model');

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _server.listen((request) async {
      final range = request.headers.value('range');
      ranges.add(range);
      final response = request.response;
      if (status != HttpStatus.ok) {
        response.statusCode = status;
        await response.close();
        return;
      }
      var start = 0;
      if (range != null && !ignoreRange) {
        start = int.parse(range.substring(6, range.length - 1));
        response.statusCode = HttpStatus.partialContent;
      }
      response.contentLength = bytes.length - start;
      try {
        for (var i = start; i < bytes.length; i += 4096) {
          final end = i + 4096 < bytes.length ? i + 4096 : bytes.length;
          response.add(bytes.sublist(i, end));
          await response.flush();
          // Arrives in pieces, as over a real network.
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        await response.close();
      } on Object {
        // The client went away.
      }
    });
  }

  Future<void> close() => _server.close(force: true);
}

void main() {
  late Directory folder;
  late Uint8List bytes;
  late _ModelServer server;

  ModelSource source({String? digest}) => ModelSource(
    url: server.url,
    fileName: 'model.gguf',
    size: bytes.length,
    sha256: digest ?? sha256.convert(bytes).toString(),
  );

  File model() => File('${folder.path}/model.gguf');
  File part() => File('${folder.path}/model.gguf.part');

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('fir-model-download-');
    bytes = Uint8List.fromList(List.generate(100000, (i) => i * 7 % 256));
    server = _ModelServer(bytes);
    await server.start();
  });

  tearDown(() async {
    await server.close();
    folder.deleteSync(recursive: true);
  });

  test('downloads, checks the digest and reports progress', () async {
    final progress = <int>[];

    final file = await ModelDownloader().download(
      source(),
      Directory('${folder.path}/models'),
      onProgress: (received, total) {
        expect(total, bytes.length);
        progress.add(received);
      },
    );

    expect(file.readAsBytesSync(), bytes);
    expect(progress.last, bytes.length);
    expect(File('${file.path}.part').existsSync(), isFalse);
  });

  test('continues a stopped download from where it stopped', () async {
    part().writeAsBytesSync(bytes.sublist(0, 30000));

    final file = await ModelDownloader().download(source(), folder);

    expect(server.ranges, ['bytes=30000-']);
    expect(file.readAsBytesSync(), bytes);
  });

  test('starts over when the server ignores the range', () async {
    server.ignoreRange = true;
    part().writeAsBytesSync(List.filled(30000, 1));

    final file = await ModelDownloader().download(source(), folder);

    expect(file.readAsBytesSync(), bytes);
  });

  test('a wrong file is deleted and never gets the model name', () async {
    await expectLater(
      ModelDownloader().download(source(digest: '0' * 64), folder),
      throwsA(
        isA<ModelDownloadException>().having(
          (e) => e.failure,
          'failure',
          ModelDownloadFailure.integrity,
        ),
      ),
    );

    expect(model().existsSync(), isFalse);
    expect(part().existsSync(), isFalse);
  });

  test(
    'cancelling stops the transfer and keeps the part to continue',
    () async {
      final cancel = CancelToken();
      await expectLater(
        ModelDownloader().download(
          source(),
          folder,
          cancel: cancel,
          onProgress: (received, _) {
            if (received > 0) cancel.cancel();
          },
        ),
        throwsA(
          isA<ModelDownloadException>().having(
            (e) => e.failure,
            'failure',
            ModelDownloadFailure.cancelled,
          ),
        ),
      );

      expect(model().existsSync(), isFalse);
      expect(part().lengthSync(), inInclusiveRange(1, bytes.length - 1));
    },
  );

  test('a server error is a network failure', () async {
    server.status = HttpStatus.internalServerError;

    await expectLater(
      ModelDownloader().download(source(), folder),
      throwsA(
        isA<ModelDownloadException>().having(
          (e) => e.failure,
          'failure',
          ModelDownloadFailure.network,
        ),
      ),
    );
  });

  test('a model already in place is not downloaded again', () async {
    model().writeAsBytesSync(bytes);

    await ModelDownloader().download(source(), folder);

    expect(server.ranges, isEmpty);
  });
}
