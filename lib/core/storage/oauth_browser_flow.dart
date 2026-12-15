import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:oauth2/oauth2.dart' as oauth2;
import 'package:url_launcher/url_launcher.dart';

typedef OAuthBrowserLauncher = Future<bool> Function(Uri url);

/// Shared loopback OAuth flow for desktop cloud providers.
///
/// Providers keep their own scopes and endpoints, while callback handling and
/// browser UX remain one canonical implementation.
class OAuthBrowserFlow {
  const OAuthBrowserFlow._();

  static Future<oauth2.Client> authorize({
    required oauth2.AuthorizationCodeGrant grant,
    List<String> scopes = const [],
    OAuthBrowserLauncher? browserLauncher,
  }) async {
    final server = await HttpServer.bind(
      InternetAddress.loopbackIPv4,
      0,
      shared: false,
    );
    final redirect = Uri(
      scheme: 'http',
      host: 'localhost',
      port: server.port,
      path: '/oauth/callback',
    );

    try {
      final state = _createState();
      final authUrl = grant.getAuthorizationUrl(
        redirect,
        scopes: scopes,
        state: state,
      );
      final launch = browserLauncher ?? _launchExternalBrowser;
      if (!await launch(authUrl)) {
        throw StateError('Yetkilendirme sayfası açılamadı.');
      }

      final params = await _waitForCallback(
        server,
        redirect.path,
        state,
      ).timeout(const Duration(minutes: 3));
      return await grant.handleAuthorizationResponse(
        Map<String, String>.from(params),
      );
    } finally {
      await server.close(force: true);
    }
  }

  static String _createState() => base64Url
      .encode(List<int>.generate(32, (_) => Random.secure().nextInt(256)))
      .replaceAll('=', '');

  static Future<bool> _launchExternalBrowser(Uri url) =>
      launchUrl(url, mode: LaunchMode.externalApplication);

  static Future<Map<String, String>> _waitForCallback(
    HttpServer server,
    String callbackPath,
    String expectedState,
  ) {
    final result = Completer<Map<String, String>>();
    late StreamSubscription<HttpRequest> subscription;
    subscription = server.listen(
      (request) async {
        try {
          if (request.uri.path != callbackPath) {
            await _writePage(
              request,
              statusCode: HttpStatus.notFound,
              message: 'Bu adres OAuth doğrulaması için kullanılmıyor.',
            );
            return;
          }

          final params = request.uri.queryParameters;
          final receivedState = params['state'];
          if (receivedState == null ||
              !_statesMatch(expectedState, receivedState)) {
            await _finishFailure(
              request,
              result,
              subscription,
              'Geçersiz veya eksik OAuth doğrulama yanıtı. Lütfen tekrar deneyin.',
              'OAuth callback doğrulaması başarısız oldu.',
            );
            return;
          }

          if (params.containsKey('error')) {
            await _finishFailure(
              request,
              result,
              subscription,
              'Yetkilendirme iptal edildi veya başarısız oldu. Lütfen tekrar deneyin.',
              'OAuth yetkilendirmesi başarısız oldu.',
            );
            return;
          }

          if (params['code'] == null || params['code']!.isEmpty) {
            await _finishFailure(
              request,
              result,
              subscription,
              'Geçersiz veya eksik OAuth doğrulama yanıtı. Lütfen tekrar deneyin.',
              'OAuth callback doğrulaması başarısız oldu.',
            );
            return;
          }

          try {
            await _writePage(
              request,
              statusCode: HttpStatus.ok,
              message:
                  'Yetkilendirme yanıtı alındı. Bağlantı doğrulanıyor; bu pencereyi kapatabilirsiniz.',
            );
          } finally {
            if (!result.isCompleted) result.complete(params);
            await subscription.cancel();
          }
        } catch (error, stackTrace) {
          if (!result.isCompleted) result.completeError(error, stackTrace);
          await subscription.cancel();
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!result.isCompleted) result.completeError(error, stackTrace);
      },
    );
    return result.future.whenComplete(subscription.cancel);
  }

  static Future<void> _finishFailure(
    HttpRequest request,
    Completer<Map<String, String>> result,
    StreamSubscription<HttpRequest> subscription,
    String browserMessage,
    String errorMessage,
  ) async {
    try {
      await _writePage(
        request,
        statusCode: HttpStatus.badRequest,
        message: browserMessage,
      );
    } finally {
      if (!result.isCompleted) result.completeError(StateError(errorMessage));
      await subscription.cancel();
    }
  }

  static bool _statesMatch(String expected, String actual) {
    if (expected.length != actual.length) return false;
    var difference = 0;
    for (var i = 0; i < expected.length; i++) {
      difference |= expected.codeUnitAt(i) ^ actual.codeUnitAt(i);
    }
    return difference == 0;
  }

  static Future<void> _writePage(
    HttpRequest request, {
    required int statusCode,
    required String message,
  }) async {
    request.response
      ..statusCode = statusCode
      ..headers.contentType = ContentType.html
      ..write(
        '<!doctype html><meta charset="utf-8">'
        '<title>Fir File Manager</title><p>${const HtmlEscape(HtmlEscapeMode.element).convert(message)}</p>',
      );
    await request.response.close();
  }
}
