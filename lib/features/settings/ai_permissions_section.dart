import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_permissions.dart';
import '../../core/ai/internet_backend.dart';
import '../../l10n/generated/app_localizations.dart';
import 'ai_permission_dialog.dart';

/// What each service on the internet may do, to give or take back.
class AiPermissionsSection extends ConsumerWidget {
  const AiPermissionsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final given = ref.watch(aiPermissionsProvider).value ?? const {};
    final chosen = ref.watch(internetSourceProvider).value;
    final permissions = ref.read(aiPermissionsProvider.notifier);
    final names = {
      for (final MapEntry(:key, :value) in given.entries) key: value.label,
      if (chosen != null) chosen.scope: chosen.name,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final MapEntry(key: scope, value: name) in names.entries) ...[
          SwitchListTile(
            key: ValueKey('ai-data-$scope'),
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.assistantPermissionData(name)),
            subtitle: Text(l10n.assistantPermissionDataHint),
            value: given.containsKey(scope),
            onChanged: (allow) {
              if (!allow) {
                unawaited(permissions.forget(scope));
              } else if (chosen?.scope == scope) {
                unawaited(askDataPermission(context, ref, chosen!));
              }
            },
          ),
          SwitchListTile(
            key: ValueKey('ai-actions-$scope'),
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.assistantPermissionActions(name)),
            subtitle: Text(l10n.assistantPermissionActionsHint),
            value: given[scope]?.actions ?? false,
            // Without the data permission nothing is asked at all.
            onChanged: given.containsKey(scope)
                ? (allow) =>
                      unawaited(permissions.setActions(scope, allowed: allow))
                : null,
          ),
        ],
      ],
    );
  }
}
