import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_backend.dart';
import 'package:fir_file_manager/core/ai/ai_exception.dart';
import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/ai_permissions.dart';
import 'package:fir_file_manager/core/ai/ai_service.dart';
import 'package:fir_file_manager/core/ai/custom_service.dart';
import 'package:fir_file_manager/core/ai/custom_service_store.dart';
import 'package:fir_file_manager/core/ai/internet_backend.dart';
import 'package:fir_file_manager/core/database/app_database.dart';
import 'package:fir_file_manager/core/security/credential_cipher.dart';
import 'package:fir_file_manager/core/security/credential_key_store.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _paths = MethodChannel('plugins.flutter.io/path_provider');

class _KeyStore extends CredentialKeyStore {
  static final _cipher = CredentialCipher.fromBase64(
    CredentialCipher.generateKeyBase64(),
  );

  @override
  Future<CredentialCipher?> cipher() async => _cipher;
}

class _Settings extends Settings {
  @override
  SettingsState build() => const SettingsState(
    loaded: true,
    assistantEnabled: true,
    aiModel: AiModelChoice(AiService.internet, 'a'),
  );
}

Matcher _fails(AiErrorCode code) =>
    throwsA(isA<AiException>().having((e) => e.code, 'code', code));

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  // The binding replaces HTTP; these tests talk to a server of their own.
  HttpOverrides.global = null;
  late Directory folder;
  late HttpServer server;
  late ProviderContainer container;
  late List<(String? key, Map<String, Object?> body)> requests;
  late int status;
  Completer<void>? holding;

  ProviderContainer start() {
    final made = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(_Settings.new),
        customServicesProvider.overrideWith(
          () => CustomServices(keyStore: _KeyStore()),
        ),
      ],
    );
    addTearDown(made.dispose);
    return made;
  }

  CustomService service({String path = 'v1', bool? tools}) => CustomService(
    id: 'a',
    name: 'X',
    address: Uri.parse('http://127.0.0.1:${server.port}/$path'),
    model: 'm',
    canUseTools: tools,
  );
  AiPermissions permissions() => container.read(aiPermissionsProvider.notifier);
  CustomServices services() => container.read(customServicesProvider.notifier);
  Future<AiReply> ask() => container
      .read(aiBackendProvider)
      .chat(
        const [AiMessage.user('merhaba')],
        tools: const [AiToolSpec(name: 't', description: 'd', parameters: {})],
      );

  setUp(() async {
    await AppDatabase.resetForTesting();
    folder = Directory.systemTemp.createTempSync('ffm_internet_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _paths,
      (call) async => folder.path,
    );
    requests = [];
    status = 200;
    holding = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = jsonDecode(await utf8.decodeStream(request));
      requests.add((
        request.headers.value('authorization'),
        body as Map<String, Object?>,
      ));
      await holding?.future;
      request.response
        ..statusCode = status
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'choices': [
              {
                'finish_reason': 'stop',
                'message': {'role': 'assistant', 'content': 'selam'},
              },
            ],
          }),
        );
      await request.response.close();
    });
    container = start();
    await services().save(service(), key: 'sk-key');
  });

  tearDown(() async {
    await server.close(force: true);
    await AppDatabase.resetForTesting();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_paths, null);
    folder.deleteSync(recursive: true);
  });

  test('nothing leaves before sending data is allowed', () async {
    await expectLater(ask(), _fails(AiErrorCode.dataNotAllowed));
    expect(requests, isEmpty);

    await permissions().allowData(permissionScope(service()), 'X');
    expect((await ask()).text, 'selam');
    expect(requests.single.$1, 'Bearer sk-key');
    expect(requests.single.$2['tools'], isNotEmpty);
  });

  test('a service that cannot call tools is not offered any', () async {
    await services().save(service(tools: false));
    await permissions().allowData(permissionScope(service()), 'X');
    await ask();
    expect(requests.single.$2, isNot(contains('tools')));
  });

  test('another address needs a new permission', () async {
    final old = permissionScope(service());
    await permissions().allowData(old, 'X');
    await permissions().setActions(old, allowed: true);

    await services().save(service(path: 'v2'));

    await expectLater(ask(), _fails(AiErrorCode.dataNotAllowed));
    expect(requests, isEmpty);
    // Going back does not bring the old permission back.
    await services().save(service());
    expect(permissions().allowsData(old), isFalse);
    expect(permissions().allowsActions(old), isFalse);
  });

  test('a deleted service loses its permission and is not asked', () async {
    final scope = permissionScope(service());
    await permissions().allowData(scope, 'X');
    await services().remove('a');
    expect(permissions().allowsData(scope), isFalse);
    await expectLater(ask(), _fails(AiErrorCode.modelRemoved));
    expect(requests, isEmpty);
  });

  test('taking the permission back stops the question on its way', () async {
    final scope = permissionScope(service());
    await permissions().allowData(scope, 'X');
    holding = Completer();
    final answer = expectLater(ask(), _fails(AiErrorCode.cancelled));
    while (requests.isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await permissions().forget(scope);
    await answer;
    holding!.complete();
  });

  test('an error of the service is explained', () async {
    await permissions().allowData(permissionScope(service()), 'X');
    status = 401;
    await expectLater(ask(), _fails(AiErrorCode.keyRejected));
  });

  group('permissions', () {
    test('are kept over a restart, "only this time" is not', () async {
      await permissions().allowData('a', 'A');
      await permissions().allowData('b', 'B');
      await permissions().setActions('b', allowed: true);
      final once = permissions().allowOnce('a');
      expect(permissions().allows(once), isTrue);

      container = start();
      await container.read(aiPermissionsProvider.future);

      expect(permissions().allowsData('a'), isTrue);
      expect(permissions().allowsActions('a'), isFalse);
      expect(permissions().allowsActions('b'), isTrue);
      expect(permissions().allows(once), isFalse);
    });

    test('actions need the permission to send data', () async {
      await permissions().setActions('a', allowed: true);
      expect(permissions().allowsActions('a'), isFalse);
      expect(permissions().allows(permissions().allowOnce('a')), isFalse);
    });

    test('taking one back ends "only this time" too', () async {
      await permissions().allowData('a', 'A');
      final once = permissions().allowOnce('a');
      await permissions().forget('a');
      await permissions().allowData('a', 'A');
      expect(permissions().allows(once), isFalse);
    });
  });
}
