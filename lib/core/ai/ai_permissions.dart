import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';

const _permissionsKey = 'settings_ai_permissions';

/// What the user allowed a model on the internet. That it exists at all
/// means that questions may be sent there.
@immutable
class AiPermission {
  const AiPermission({required this.label, this.actions = false});

  /// The service's name, to list it in the settings.
  final String label;

  /// Whether it may look around on this computer and propose operations
  /// without asking each time.
  final bool actions;
}

/// Why a scan or a proposal of a model on the internet is allowed. The
/// permission can be taken back, so it is checked again at each use.
@immutable
class ActionGrant {
  const ActionGrant(this.scope, {this.once});

  final String scope;

  /// Set for "only this time".
  final int? once;
}

/// The permissions per service. Nothing is allowed until they are loaded.
class AiPermissions extends AsyncNotifier<Map<String, AiPermission>> {
  final Map<int, String> _once = {};
  var _nextOnce = 0;

  @override
  Future<Map<String, AiPermission>> build() async {
    final database = await AppDatabase.getInstance();
    final record = await database.getSetting(_permissionsKey);
    if (record == null) return const {};
    final stored = jsonDecode(record.valueJson);
    return {
      if (stored is Map)
        for (final MapEntry(:key, :value) in stored.entries)
          if (value case {'label': final String label})
            '$key': AiPermission(
              label: label,
              actions: value['actions'] == true,
            ),
    };
  }

  bool allowsData(String scope) => state.value?.containsKey(scope) ?? false;

  bool allowsActions(String scope) => state.value?[scope]?.actions ?? false;

  bool allows(ActionGrant grant) =>
      allowsData(grant.scope) &&
      (grant.once == null
          ? allowsActions(grant.scope)
          : _once[grant.once] == grant.scope);

  Future<void> allowData(String scope, String label) async {
    final all = await future;
    await _write({
      ...all,
      scope: AiPermission(label: label, actions: all[scope]?.actions ?? false),
    });
  }

  /// Always, or no longer. It needs the permission to send data.
  Future<void> setActions(String scope, {required bool allowed}) async {
    final all = await future;
    final old = all[scope];
    if (old == null) return;
    if (!allowed) _once.removeWhere((_, owner) => owner == scope);
    await _write({
      ...all,
      scope: AiPermission(label: old.label, actions: allowed),
    });
  }

  /// For one question and the cards it leads to.
  ActionGrant allowOnce(String scope) {
    _once[_nextOnce] = scope;
    return ActionGrant(scope, once: _nextOnce++);
  }

  /// Takes back everything [scope] was allowed.
  Future<void> forget(String scope) async {
    _once.removeWhere((_, owner) => owner == scope);
    final all = await future;
    if (!all.containsKey(scope)) return;
    await _write({...all}..remove(scope));
  }

  Future<void> _write(Map<String, AiPermission> all) async {
    // Effective at once; what is taken back must not wait for the disk.
    state = AsyncData(all);
    final database = await AppDatabase.getInstance();
    await database.setSetting(
      _permissionsKey,
      jsonEncode({
        for (final MapEntry(:key, :value) in all.entries)
          key: {'label': value.label, 'actions': value.actions},
      }),
    );
  }
}

final aiPermissionsProvider =
    AsyncNotifierProvider<AiPermissions, Map<String, AiPermission>>(
      AiPermissions.new,
    );
