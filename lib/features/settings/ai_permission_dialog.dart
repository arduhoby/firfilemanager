import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_permissions.dart';
import '../../core/ai/internet_backend.dart';
import '../../l10n/generated/app_localizations.dart';

/// Asks whether questions may be sent to [source], unless that is allowed
/// already. False when the user said no.
Future<bool> askDataPermission(
  BuildContext context,
  WidgetRef ref,
  InternetSource source,
) async {
  final permissions = ref.read(aiPermissionsProvider.notifier);
  await ref.read(aiPermissionsProvider.future);
  if (permissions.allowsData(source.scope)) return true;
  if (!context.mounted) return false;
  final allowed = await showDialog<bool>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context)!;
      return AlertDialog(
        title: Text(l10n.assistantDataTitle(source.name)),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.assistantDataSent(source.host)),
                const SizedBox(height: 12),
                Text(l10n.assistantDataTerms),
                const SizedBox(height: 12),
                Text(l10n.assistantDataActions),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('assistant-data-allow'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.assistantDataAllow),
          ),
        ],
      );
    },
  );
  if (allowed != true) return false;
  await permissions.allowData(source.scope, source.name);
  return true;
}
