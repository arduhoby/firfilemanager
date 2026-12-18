import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fir_file_manager/core/storage/oauth_browser_flow.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:oauth2/oauth2.dart' as oauth2;

void main() {
  group('OAuthBrowserFlow', () {
    test('accepts a callback only when its state matches', () async {
      final tokenServer = await _startTokenServer();
      addTearDown(tokenServer.close);
      final grant = _grant(tokenServer);

      final client = await OAuthBrowserFlow.authorize(
        grant: grant,
        browserLauncher: (authorizationUrl) async {
          final callback = Uri.parse(
            authorizationUrl.queryParameters['redirect_uri']!,
          );
          expect(callback.host, 'localhost');
          expect(callback.hasPort, isTrue);
          expect(callback.port, greaterThan(0));
          expect(callback.path, '/oauth/callback');
          unawaited(
            http.get(
              callback.replace(
                queryParameters: {
                  'code': 'test-code',
                  'state': authorizationUrl.queryParameters['state']!,
                },
              ),
            ),
          );
          return true;
        },
      );

      expect(client.credentials.accessToken, 'access-token');
      client.close();
    });

    for (final callback in <String, Map<String, String>>{
      'missing state': {'code': 'test-code'},
      'mismatched state': {'code': 'test-code', 'state': 'not-the-state'},
    }.entries) {
      test('${callback.key} is rejected with a clear callback page', () async {
        final tokenServer = await _startTokenServer();
        addTearDown(tokenServer.close);
        late Future<http.Response> browserResponse;

        await expectLater(
          OAuthBrowserFlow.authorize(
            grant: _grant(tokenServer),
            browserLauncher: (authorizationUrl) async {
              final redirect = Uri.parse(
                authorizationUrl.queryParameters['redirect_uri']!,
              );
              browserResponse = http.get(
                redirect.replace(queryParameters: callback.value),
              );
              return true;
            },
          ),
          throwsA(isA<StateError>()),
        );

        final response = await browserResponse;
        expect(response.statusCode, HttpStatus.badRequest);
        expect(
          response.body,
          anyOf(contains('Geçersiz veya eksik'), contains('başarısız')),
        );
      });
    }

    test(
      'OAuth error with a matching state shows a cancellation page',
      () async {
        final tokenServer = await _startTokenServer();
        addTearDown(tokenServer.close);
        late Future<http.Response> browserResponse;

        await expectLater(
          OAuthBrowserFlow.authorize(
            grant: _grant(tokenServer),
            browserLauncher: (authorizationUrl) async {
              final redirect = Uri.parse(
                authorizationUrl.queryParameters['redirect_uri']!,
              );
              browserResponse = http.get(
                redirect.replace(
                  queryParameters: {
                    'error': 'access_denied',
                    'state': authorizationUrl.queryParameters['state']!,
                  },
                ),
              );
              return true;
            },
          ),
          throwsA(isA<StateError>()),
        );

        expect((await browserResponse).body, contains('Yetkilendirme iptal'));
      },
    );

    test('OAuth error with a mismatched state is treated as invalid', () async {
      final tokenServer = await _startTokenServer();
      addTearDown(tokenServer.close);
      late Future<http.Response> browserResponse;

      await expectLater(
        OAuthBrowserFlow.authorize(
          grant: _grant(tokenServer),
          browserLauncher: (authorizationUrl) async {
            final redirect = Uri.parse(
              authorizationUrl.queryParameters['redirect_uri']!,
            );
            browserResponse = http.get(
              redirect.replace(
                queryParameters: {
                  'error': 'access_denied',
                  'state': 'wrong-state',
                },
              ),
            );
            return true;
          },
        ),
        throwsA(isA<StateError>()),
      );

      expect((await browserResponse).body, contains('Geçersiz veya eksik'));
    });
  });

  test('random OAuth state is a 32-byte base64url value', () async {
    final tokenServer = await _startTokenServer();
    addTearDown(tokenServer.close);
    String? state;

    await expectLater(
      OAuthBrowserFlow.authorize(
        grant: _grant(tokenServer),
        browserLauncher: (url) async {
          state = url.queryParameters['state'];
          return false;
        },
      ),
      throwsA(isA<StateError>()),
    );

    expect(base64Url.decode('$state='), hasLength(32));
  });
}

oauth2.AuthorizationCodeGrant _grant(HttpServer tokenServer) =>
    oauth2.AuthorizationCodeGrant(
      '00000000-0000-0000-0000-000000000000',
      Uri.parse('http://127.0.0.1:${tokenServer.port}/authorize'),
      Uri.parse('http://127.0.0.1:${tokenServer.port}/token'),
    );

Future<HttpServer> _startTokenServer() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  unawaited(
    server.forEach((request) async {
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({'access_token': 'access-token', 'token_type': 'Bearer'}),
      );
      await request.response.close();
    }),
  );
  return server;
}
