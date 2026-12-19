import 'dart:convert';
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_exception.dart';
import 'package:fir_file_manager/core/ai/custom_service_client.dart';
import 'package:flutter_test/flutter_test.dart';

const _key = 'sk-very-secret-key';

typedef _Answer = (int, Object?);

/// A service whose behaviour each test decides.
class _Service {
  late HttpServer _http;
  final keys = <String?>[];
  final bodies = <Map<String, Object?>>[];
  final headers = <String, String>{};
  late _Answer Function(Map<String, Object?>? body) answer;

  Uri get address => Uri.parse('http://127.0.0.1:${_http.port}/v1');

  Future<void> open() async {
    _http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _http.listen((request) async {
      keys.add(request.headers.value(HttpHeaders.authorizationHeader));
      final text = await utf8.decoder.bind(request).join();
      final body = text.isEmpty
          ? null
          : (jsonDecode(text) as Map).cast<String, Object?>();
      if (body != null) bodies.add(body);
      final (status, reply) = answer(body);
      request.response.statusCode = status;
      headers.forEach(request.response.headers.set);
      request.response.write(jsonEncode(reply));
      await request.response.close();
    });
  }

  Future<void> close() => _http.close(force: true);
}

_Answer _error(int status, String message) => (
  status,
  {
    'error': {'message': message},
  },
);

_Answer _reply({bool tool = false}) => (
  200,
  {
    'choices': [
      {
        'message': tool
            ? {
                'tool_calls': [
                  {
                    'id': '1',
                    'function': {
                      'name': 'report_number',
                      'arguments': '{"number": 7}',
                    },
                  },
                ],
              }
            : {'content': '7'},
      },
    ],
  },
);

void main() {
  late _Service service;
  setUp(() async {
    service = _Service();
    await service.open();
  });
  tearDown(() => service.close());

  CustomServiceClient client({String? key = _key}) {
    final client = CustomServiceClient(
      address: service.address,
      key: key,
      timeout: const Duration(seconds: 5),
    );
    addTearDown(client.close);
    return client;
  }

  Matcher fails(AiErrorCode code) =>
      throwsA(isA<AiException>().having((e) => e.code, 'code', code));

  group('models', () {
    test('are listed with what the service says about prices', () async {
      service.answer = (_) => (
        200,
        {
          'data': [
            {
              'id': 'paid',
              'pricing': {'prompt': '0.1', 'completion': '0'},
            },
            {
              'id': 'free',
              'pricing': {'prompt': '0', 'completion': '0'},
            },
            {'id': 'unknown'},
          ],
        },
      );

      final models = await client().models();

      expect(
        [for (final m in models!) (m.id, m.isFree)],
        [('free', true), ('paid', false), ('unknown', null)],
      );
      expect(service.keys, ['Bearer $_key']);
    });

    test('a bare list is read, a service without one is no error', () async {
      service.answer = (_) => (
        200,
        [
          {'id': 'm'},
        ],
      );
      expect((await client().models())!.single.id, 'm');

      service.answer = (_) => _error(404, 'no such page');
      expect(await client().models(), isNull);
    });
  });

  group('a trial', () {
    test('finds a model that calls tools, and one that does not', () async {
      service.answer = (_) => _reply(tool: true);
      expect((await client().tryModel('m')).canUseTools, isTrue);

      service.answer = (_) => _reply();
      expect((await client().tryModel('m')).canUseTools, isFalse);
    });

    test('leaves out the fields the service refuses', () async {
      service.answer = (body) => body!.containsKey('max_tokens')
          ? _error(400, 'use max_completion_tokens instead of max_tokens')
          : body.containsKey('temperature')
          ? _error(422, 'temperature is not supported')
          : _reply(tool: true);

      final trial = await client().tryModel('m');

      expect(trial.canUseTools, isTrue);
      expect(trial.refusedFields, {'max_tokens', 'temperature'});
      expect(service.bodies, hasLength(3));
    });

    test('a service that refuses tools can still chat', () async {
      service.answer = (body) => body!.containsKey('tools')
          ? _error(404, 'No endpoints found that support tool use')
          : _reply();

      expect((await client().tryModel('m')).canUseTools, isFalse);
    });

    test('a refusal that stays the same ends the trial', () async {
      service.answer = (_) => _error(400, 'temperature, max_tokens, tools');

      await expectLater(client().tryModel('m'), fails(AiErrorCode.serverError));
      expect(service.bodies, hasLength(4));
    });

    test('tells the errors apart and does not try again', () async {
      for (final (status, code) in [
        (401, AiErrorCode.keyRejected),
        (402, AiErrorCode.outOfCredit),
        (404, AiErrorCode.modelRemoved),
        (429, AiErrorCode.rateLimited),
        (500, AiErrorCode.serverError),
      ]) {
        service.bodies.clear();
        service.answer = (_) => _error(status, 'no');
        await expectLater(client().tryModel('m'), fails(code));
        expect(service.bodies, hasLength(1), reason: '$status');
      }
    });

    test('says how long the service asks to wait', () async {
      service
        ..headers['retry-after'] = '30'
        ..answer = (_) => _error(429, 'slow down');

      await expectLater(
        client().tryModel('m'),
        throwsA(
          isA<AiException>().having(
            (e) => e.retryAfter,
            'retryAfter',
            const Duration(seconds: 30),
          ),
        ),
      );
    });
  });

  group('the key', () {
    test('is not in an error that repeats it', () async {
      for (final status in [400, 401, 402, 429, 500]) {
        service.answer = (_) => _error(status, 'bad key $_key');
        await expectLater(
          client().tryModel('m'),
          throwsA(
            isA<AiException>().having(
              (e) => '$e',
              'text',
              isNot(contains(_key)),
            ),
          ),
        );
      }
    });

    test('and the question follow no redirect', () async {
      final other = _Service()..answer = (_) => _reply();
      await other.open();
      addTearDown(other.close);
      for (final status in [301, 302, 303, 307, 308]) {
        service
          ..headers['location'] = '${other.address}/models'
          ..answer = (_) => (status, null);
        await expectLater(client().models(), throwsA(isA<AiException>()));
        await expectLater(client().tryModel('m'), throwsA(isA<AiException>()));
      }
      expect(other.keys, isEmpty);
    });

    test('is refused for an unencrypted or broken use, unnamed', () {
      for (final (address, key) in [
        ('http://192.168.2.5/v1', _key),
        ('https://x.com/v1', '$_key\n'),
      ]) {
        expect(
          () => CustomServiceClient(address: Uri.parse(address), key: key),
          throwsA(
            isA<ArgumentError>().having(
              (e) => '$e',
              'text',
              isNot(contains(_key)),
            ),
          ),
        );
      }
    });
  });

  test('a server that does not speak https is told as an app error', () async {
    final client = CustomServiceClient(
      address: service.address.replace(scheme: 'https'),
      key: _key,
    );
    addTearDown(client.close);
    await expectLater(client.models(), fails(AiErrorCode.unreachable));
  });
}
