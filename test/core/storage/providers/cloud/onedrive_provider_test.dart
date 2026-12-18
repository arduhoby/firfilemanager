import 'dart:convert';

import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/providers/cloud/onedrive_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/env.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:oauth2/oauth2.dart' as oauth2;

void main() {
  group('Microsoft Graph item URI paths', () {
    final cases = <({String path, String? relationship, String expected})>[
      (
        path: '/',
        relationship: 'children',
        expected: 'https://graph.microsoft.com/v1.0/me/drive/root/children',
      ),
      (
        path: '/Projects',
        relationship: null,
        expected: 'https://graph.microsoft.com/v1.0/me/drive/root:/Projects',
      ),
      (
        path: '/Projects',
        relationship: 'children',
        expected:
            'https://graph.microsoft.com/v1.0/me/drive/root:/Projects:/children',
      ),
      (
        path: '/A folder/file #1?.txt',
        relationship: 'content',
        expected:
            'https://graph.microsoft.com/v1.0/me/drive/root:/A%20folder/file%20%231%3F.txt:/content',
      ),
      (
        path: '/Klasör/özet.txt',
        relationship: 'copy',
        expected:
            'https://graph.microsoft.com/v1.0/me/drive/root:/Klas%C3%B6r/%C3%B6zet.txt:/copy',
      ),
    ];

    for (final value in cases) {
      test('builds ${value.relationship ?? 'item'} URI for ${value.path}', () {
        expect(
          OneDriveProvider.graphUriForPath(
            value.path,
            relationship: value.relationship,
          ).toString(),
          value.expected,
        );
      });
    }
  });

  group('OneDrive client ID resolution', () {
    test(
      'uses the bundled application ID when no internal override exists',
      () {
        expect(
          OneDriveProvider.resolveClientId(
            override: null,
            fallback: Env.oneDriveClientId,
          ),
          Env.oneDriveClientId,
        );
        expect(
          OneDriveProvider.resolveClientId(
            override: '  ',
            fallback: Env.oneDriveClientId,
          ),
          Env.oneDriveClientId,
        );
      },
    );

    test('keeps a non-blank internal override, including a placeholder', () {
      expect(
        OneDriveProvider.resolveClientId(
          override: '  00000000-0000-0000-0000-000000000000  ',
          fallback: 'bundled-client-id',
        ),
        '00000000-0000-0000-0000-000000000000',
      );
      expect(
        OneDriveProvider.resolveClientId(
          override: 'YOUR_ONEDRIVE_CLIENT_ID',
          fallback: 'bundled-client-id',
        ),
        'YOUR_ONEDRIVE_CLIENT_ID',
      );
    });
  });

  test(
    'invalid OneDrive Client ID is rejected before browser launch',
    () async {
      final provider = OneDriveProvider(
        ConnectionProfile(
          type: ConnectionType.onedrive,
          name: 'OneDrive',
          authMethod: AuthMethod.oauth2,
        ),
        clientId: '  invalid-client-id  ',
      );

      await expectLater(provider.connect(), throwsA(isA<StorageException>()));
    },
  );

  test(
    'OneDrive public-client grant sends PKCE verifier without a secret',
    () async {
      final recordingClient = _RecordingHttpClient();
      final grant = OneDriveProvider.createAuthorizationGrant(
        clientId: '00000000-0000-0000-0000-000000000000',
        authorizationEndpoint: Uri.parse('https://example.test/authorize'),
        tokenEndpoint: Uri.parse('https://example.test/token'),
        httpClient: recordingClient,
      );
      final authorizationUrl = grant.getAuthorizationUrl(
        Uri.parse('http://localhost:45678/oauth/callback'),
        state: 'expected-state',
      );
      expect(authorizationUrl.queryParameters['code_challenge'], isNotEmpty);
      expect(authorizationUrl.queryParameters['code_challenge_method'], 'S256');

      final client = await grant.handleAuthorizationResponse({
        'code': 'test-authorization-code',
        'state': authorizationUrl.queryParameters['state']!,
      });
      addTearDown(client.close);

      expect(
        recordingClient.request.headers.containsKey('authorization'),
        isFalse,
      );
      expect(
        recordingClient.form['client_id'],
        '00000000-0000-0000-0000-000000000000',
      );
      expect(recordingClient.form['code'], 'test-authorization-code');
      expect(
        recordingClient.form['redirect_uri'],
        'http://localhost:45678/oauth/callback',
      );
      expect(recordingClient.form['grant_type'], 'authorization_code');
      expect(recordingClient.form['code_verifier'], isNotEmpty);
      expect(recordingClient.form.containsKey('client_secret'), isFalse);
    },
  );

  test(
    'OneDrive OAuth errors retain safe provider detail without secrets',
    () async {
      final provider = OneDriveProvider(
        ConnectionProfile(type: ConnectionType.onedrive, name: 'OneDrive'),
        clientId: '00000000-0000-0000-0000-000000000000',
        authorize: ({required grant, required scopes}) =>
            throw oauth2.AuthorizationException(
              'invalid_client',
              'Uygulama etkin değil; client_secret=should-not-be-shown',
              null,
            ),
      );

      await expectLater(
        provider.connect(),
        throwsA(
          isA<StorageException>()
              .having(
                (error) => error.message,
                'message',
                contains('invalid_client'),
              )
              .having(
                (error) => error.message,
                'message',
                contains('Uygulama etkin değil'),
              )
              .having(
                (error) => error.message,
                'message',
                isNot(contains('should-not-be-shown')),
              ),
        ),
      );
    },
  );
}

class _RecordingHttpClient extends http.BaseClient {
  late http.BaseRequest request;
  late Map<String, String> form;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest baseRequest) async {
    request = baseRequest;
    final body = await utf8.decoder.bind(baseRequest.finalize()).join();
    form = Uri.splitQueryString(body);
    return http.StreamedResponse(
      Stream.value(
        utf8.encode(
          jsonEncode({'access_token': 'access-token', 'token_type': 'Bearer'}),
        ),
      ),
      200,
      headers: const {'content-type': 'application/json'},
    );
  }
}
