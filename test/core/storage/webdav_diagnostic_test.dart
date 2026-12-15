import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_diagnostic.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  WebdavDiagnostic context({
    WebdavTransferStage stage = WebdavTransferStage.put,
  }) => WebdavDiagnostic(
    operationId: 'transfer-7',
    remoteHost: 'https://user:secret@example.test/path?token=hidden',
    remotePort: 8443,
    localPort: 51342,
    splittingEnabled: true,
    partSize: 4,
    partNumber: 2,
    preparedBytes: 8,
    sentBytes: 4,
    stage: stage,
  );

  test('keeps configured remote and local ports separate', () {
    final result = context().classify(
      const SocketException('connection refused', port: 9),
    );

    expect(result.remoteHost, 'example.test');
    expect(result.remotePort, 8443);
    expect(result.localPort, 51342);
    expect(result.userMessage, contains('example.test:8443'));
    expect(result.userMessage, isNot(contains('51342')));
  });

  test('classifies timeout, cancellation, disconnect and HTTP status', () {
    expect(
      context().classify(TimeoutException('timed out')).failureClass,
      WebdavFailureClass.timeout,
    );
    expect(
      context()
          .classify(
            DioException(
              requestOptions: RequestOptions(path: '/'),
              type: DioExceptionType.cancel,
            ),
          )
          .failureClass,
      WebdavFailureClass.cancelled,
    );
    expect(
      context().classify(const SocketException('lost')).failureClass,
      WebdavFailureClass.disconnected,
    );
    final server = context().classify(
      DioException(
        requestOptions: RequestOptions(path: '/'),
        response: Response<void>(
          requestOptions: RequestOptions(path: '/'),
          statusCode: 503,
        ),
      ),
    );
    expect(server.failureClass, WebdavFailureClass.server);
    expect(server.httpStatus, 503);
  });

  test('uses safe output for every WebDAV transfer stage', () {
    for (final stage in WebdavTransferStage.values) {
      final result = context(stage: stage).classify(Exception('secret'));
      expect(result.userMessage, contains('example.test:8443'));
      expect(result.developerMessage, contains('stage=${stage.name}'));
      expect(result.userMessage, isNot(contains('secret')));
      expect(result.developerMessage, isNot(contains('secret')));
      expect(result.userMessage, isNot(contains('user:secret')));
    }
  });
}
