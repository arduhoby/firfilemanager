import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../security/credential_key_store.dart';
import 'ai_permissions.dart';
import 'custom_service.dart';
import 'internet_backend.dart';

const _servicesKey = 'settings_ai_services';

/// The services the user added. Their keys are sealed like the connection
/// passwords and never part of the state.
class CustomServices extends AsyncNotifier<List<CustomService>> {
  CustomServices({CredentialKeyStore? keyStore})
    : _keyStore = keyStore ?? CredentialKeyStore();

  final CredentialKeyStore _keyStore;

  /// Keys for this session only, when the keychain is not available.
  final Map<String, String> _unsaved = {};

  static String _credential(String id) => 'ai_service:$id';

  @override
  Future<List<CustomService>> build() async {
    final database = await AppDatabase.getInstance();
    final record = await database.getSetting(_servicesKey);
    if (record == null) return const [];
    final stored = jsonDecode(record.valueJson);
    return [
      if (stored is List)
        for (final raw in stored) ?CustomService.fromJson(raw),
    ];
  }

  /// Adds [service] or replaces the one with its id. A null [key] keeps the
  /// saved one, as long as the address stays on the same server; an empty one
  /// removes it. False when the key is only kept until the app closes.
  Future<bool> save(CustomService service, {String? key}) async {
    final services = [...await future];
    final index = services.indexWhere((s) => s.id == service.id);
    final moved =
        index >= 0 && services[index].address.origin != service.address.origin;
    // A permission was for the old address.
    if (index >= 0 && services[index].address != service.address) {
      await _forgetPermission(services[index]);
    }
    var saved = true;
    if (key != null && key.isNotEmpty) {
      saved = await _writeKey(service, key);
    } else if (key != null || moved) {
      await _deleteKey(service.id);
    }
    index < 0 ? services.add(service) : services[index] = service;
    await _write(services);
    return saved;
  }

  Future<void> remove(String id) async {
    for (final service in await future) {
      if (service.id == id) await _forgetPermission(service);
    }
    await _deleteKey(id);
    await _write([...(await future).where((s) => s.id != id)]);
  }

  Future<void> _forgetPermission(CustomService service) =>
      ref.read(aiPermissionsProvider.notifier).forget(permissionScope(service));

  /// The key of [service]; null when it has none, or when the key was given
  /// for another server.
  Future<String?> keyFor(CustomService service) async {
    if (!mayReceiveKey(service.address)) return null;
    final String text;
    if (_unsaved[service.id] case final unsaved?) {
      text = unsaved;
    } else {
      final database = await AppDatabase.getInstance();
      final sealed = await database.getSealedCredential(
        _credential(service.id),
      );
      if (sealed == null) return null;
      final cipher = await _keyStore.cipher();
      if (cipher == null) return null;
      try {
        text = cipher.open(sealed);
      } on FormatException {
        debugPrint('AI SERVICE KEY UNREADABLE: ${service.id}');
        return null;
      }
    }
    final end = text.indexOf(' ');
    return text.substring(0, end) == service.address.origin
        ? text.substring(end + 1)
        : null;
  }

  Future<bool> _writeKey(CustomService service, String key) async {
    if (!mayReceiveKey(service.address) || !isUsableKey(key)) {
      throw ArgumentError('the key cannot be sent to this address');
    }
    // The key is tied to the server it was given for.
    final text = '${service.address.origin} $key';
    await _deleteKey(service.id);
    final cipher = await _keyStore.cipher();
    if (cipher == null) {
      _unsaved[service.id] = text;
      return false;
    }
    final database = await AppDatabase.getInstance();
    await database.upsertSealedCredential(
      _credential(service.id),
      cipher.seal(text),
    );
    return true;
  }

  Future<void> _deleteKey(String id) async {
    _unsaved.remove(id);
    final database = await AppDatabase.getInstance();
    await database.deleteSealedCredential(_credential(id));
  }

  Future<void> _write(List<CustomService> services) async {
    final database = await AppDatabase.getInstance();
    await database.setSetting(
      _servicesKey,
      jsonEncode([for (final service in services) service.toJson()]),
    );
    state = AsyncData(services);
  }
}

final customServicesProvider =
    AsyncNotifierProvider<CustomServices, List<CustomService>>(
      CustomServices.new,
    );
