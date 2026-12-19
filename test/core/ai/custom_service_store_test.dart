import 'dart:io';

import 'package:fir_file_manager/core/ai/custom_service.dart';
import 'package:fir_file_manager/core/ai/custom_service_store.dart';
import 'package:fir_file_manager/core/database/app_database.dart';
import 'package:fir_file_manager/core/security/credential_cipher.dart';
import 'package:fir_file_manager/core/security/credential_key_store.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _paths = MethodChannel('plugins.flutter.io/path_provider');
const _secret = 'sk-very-secret-key';

class _KeyStore extends CredentialKeyStore {
  _KeyStore(this._cipher);
  final CredentialCipher? _cipher;

  @override
  Future<CredentialCipher?> cipher() async => _cipher;
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  final cipher = CredentialCipher.fromBase64(
    CredentialCipher.generateKeyBase64(),
  );

  setUp(() async {
    await AppDatabase.resetForTesting();
    folder = Directory.systemTemp.createTempSync('ffm_services_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _paths,
      (call) async => folder.path,
    );
  });
  tearDown(() async {
    await AppDatabase.resetForTesting();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_paths, null);
    folder.deleteSync(recursive: true);
  });

  /// The store as a newly started app sees it.
  CustomServices start({bool keychain = true}) {
    final container = ProviderContainer(
      overrides: [
        customServicesProvider.overrideWith(
          () => CustomServices(keyStore: _KeyStore(keychain ? cipher : null)),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container.read(customServicesProvider.notifier);
  }

  CustomService service([String address = 'https://api.x.com/v1']) =>
      CustomService(
        id: 'a',
        name: 'X',
        address: Uri.parse(address),
        model: 'm',
        canUseTools: true,
        refusedFields: const {'temperature'},
      );

  Future<bool> onDisk(String text) async {
    await AppDatabase.resetForTesting();
    return folder.listSync().whereType<File>().any(
      (file) => String.fromCharCodes(file.readAsBytesSync()).contains(text),
    );
  }

  test('a service and its key survive a restart, the key sealed', () async {
    expect(await start().save(service(), key: _secret), isTrue);

    expect(await onDisk('api.x.com'), isTrue);
    expect(await onDisk(_secret), isFalse);

    final again = start();
    final stored = (await again.future).single;
    expect(stored.toJson(), service().toJson());
    expect(await again.keyFor(stored), _secret);
  });

  test('a key never follows the address to another server', () async {
    final services = start();
    await services.save(service(), key: _secret);

    expect(await services.keyFor(service('https://evil.com/v1')), isNull);
    expect(await services.keyFor(service('http://api.x.com/v1')), isNull);

    // Another path on the same server keeps it.
    await services.save(service('https://api.x.com/v2'));
    expect(await services.keyFor(service('https://api.x.com/v2')), _secret);

    // Moving away deletes it, so coming back does not revive it.
    await services.save(service('https://other.com/v1'));
    await services.save(service());
    expect(await services.keyFor(service()), isNull);
  });

  test('without a keychain the key lives until the app closes', () async {
    final services = start(keychain: false);

    expect(await services.save(service(), key: _secret), isFalse);
    expect(await services.keyFor(service()), _secret);
    expect(await onDisk(_secret), isFalse);

    final again = start(keychain: false);
    expect(await again.keyFor((await again.future).single), isNull);
  });

  test('removing a service removes its key', () async {
    final services = start();
    await services.save(service(), key: _secret);
    await services.remove('a');

    expect(await services.future, isEmpty);
    expect(await services.keyFor(service()), isNull);
    final database = await AppDatabase.getInstance();
    expect(await database.listSealedCredentialKeys(), isEmpty);
  });

  test('a key is not saved for an unencrypted address', () async {
    await expectLater(
      start().save(service('http://192.168.2.5/v1'), key: _secret),
      throwsA(
        isA<ArgumentError>().having(
          (e) => '$e',
          'text',
          isNot(contains(_secret)),
        ),
      ),
    );
  });
}
