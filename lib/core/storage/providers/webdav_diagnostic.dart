import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';

import '../storage_provider.dart';

enum WebdavTransferStage { preparation, put, publishing, verification, cleanup }

enum WebdavFailureClass { cancelled, timeout, disconnected, protocol, server }

/// Safe WebDAV transfer context. It deliberately excludes credentials, URLs,
/// request headers and raw exception text.
class WebdavDiagnostic {
  const WebdavDiagnostic({
    required this.operationId,
    required this.remoteHost,
    required this.remotePort,
    required this.splittingEnabled,
    required this.partSize,
    required this.partNumber,
    required this.preparedBytes,
    required this.sentBytes,
    required this.stage,
    this.localPort,
    this.httpStatus,
    this.failureClass,
  });

  final String? operationId;
  final String remoteHost;
  final int remotePort;
  final int? localPort;
  final bool splittingEnabled;
  final int partSize;
  final int partNumber;
  final int preparedBytes;
  final int sentBytes;
  final WebdavTransferStage stage;
  final int? httpStatus;
  final WebdavFailureClass? failureClass;

  WebdavDiagnostic classify(Object error, {bool cancelled = false}) {
    final cause = _rootCause(error);
    final responseStatus = cause is DioException
        ? cause.response?.statusCode
        : null;
    return WebdavDiagnostic(
      operationId: operationId,
      remoteHost: _safeHost(remoteHost),
      remotePort: remotePort,
      localPort: localPort,
      splittingEnabled: splittingEnabled,
      partSize: partSize,
      partNumber: partNumber,
      preparedBytes: preparedBytes,
      sentBytes: sentBytes,
      stage: stage,
      httpStatus: responseStatus ?? httpStatus,
      failureClass:
          cancelled ||
              cause is DioException && cause.type == DioExceptionType.cancel
          ? WebdavFailureClass.cancelled
          : _failureClassFor(cause, responseStatus ?? httpStatus),
    );
  }

  String get userMessage {
    final status = httpStatus == null ? '' : ' HTTP $httpStatus.';
    if (httpStatus == 423) {
      return 'WebDAV $remoteHost:$remotePort — ${_stageLabel(stage)}: '
          'sunucu klasörü kilitli tuttu, birkaç denemeden sonra da '
          'açılmadı.$status';
    }
    return 'WebDAV $remoteHost:$remotePort — ${_stageLabel(stage)}: '
        '${_failureLabel(failureClass)}.$status';
  }

  String get developerMessage =>
      'operation=${operationId ?? 'unknown'} provider=webdav '
      'stage=${stage.name} remote=$remoteHost:$remotePort '
      'localPort=${localPort ?? 'unknown'} splitting=$splittingEnabled '
      'partSize=$partSize part=$partNumber prepared=$preparedBytes '
      'sent=$sentBytes httpStatus=${httpStatus ?? 'none'} '
      'errorClass=${failureClass?.name ?? 'none'}';

  static Object _rootCause(Object error) {
    var current = error;
    while (current is StorageException && current.cause != null) {
      current = current.cause!;
    }
    return current;
  }

  static WebdavFailureClass _failureClassFor(Object error, int? status) {
    if (status != null) return WebdavFailureClass.server;
    if (error is DioException && error.error != null) {
      return _failureClassFor(error.error!, status);
    }
    if (error is TimeoutException ||
        error is DioException &&
            (error.type == DioExceptionType.connectionTimeout ||
                error.type == DioExceptionType.sendTimeout ||
                error.type == DioExceptionType.receiveTimeout)) {
      return WebdavFailureClass.timeout;
    }
    if (error is SocketException ||
        error is DioException &&
            error.type == DioExceptionType.connectionError) {
      return WebdavFailureClass.disconnected;
    }
    return WebdavFailureClass.protocol;
  }

  static String _safeHost(String host) {
    final parsed = Uri.tryParse(host);
    if (parsed == null || parsed.host.isEmpty) return host;
    return parsed.host;
  }

  static String _stageLabel(WebdavTransferStage stage) => switch (stage) {
    WebdavTransferStage.preparation => 'hazırlama aşaması',
    WebdavTransferStage.put => 'yükleme aşaması',
    WebdavTransferStage.publishing => 'yayınlama aşaması',
    WebdavTransferStage.verification => 'doğrulama aşaması',
    WebdavTransferStage.cleanup => 'temizleme aşaması',
  };

  static String _failureLabel(WebdavFailureClass? failure) => switch (failure) {
    WebdavFailureClass.cancelled => 'iptal edildi',
    WebdavFailureClass.timeout => 'zaman aşımı',
    WebdavFailureClass.disconnected => 'bağlantı kesildi',
    WebdavFailureClass.server => 'sunucu hatası',
    WebdavFailureClass.protocol || null => 'protokol hatası',
  };
}
