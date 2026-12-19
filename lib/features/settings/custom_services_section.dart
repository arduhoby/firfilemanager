import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/custom_service.dart';
import '../../core/ai/custom_service_store.dart';
import '../../l10n/generated/app_localizations.dart';
import 'custom_service_dialog.dart';

/// The services the user added by address. They can be set up and tried
/// here; the assistant cannot use one before the permission for models on
/// the internet exists.
class CustomServicesSection extends ConsumerWidget {
  const CustomServicesSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final services = ref.watch(customServicesProvider).value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          dense: true,
          visualDensity: VisualDensity.compact,
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.assistantServicesTitle),
          subtitle: Text(
            l10n.assistantServicesHint,
            style: theme.textTheme.bodySmall,
          ),
          trailing: TextButton(
            key: const ValueKey('assistant-service-add'),
            onPressed: services == null
                ? null
                : () => unawaited(CustomServiceDialog.show(context)),
            child: Text(l10n.assistantServiceAdd),
          ),
        ),
        for (final service in services ?? const <CustomService>[])
          ListTile(
            key: ValueKey('assistant-service-${service.id}'),
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: const EdgeInsets.only(left: 12),
            title: Text('${service.name} · ${service.model}'),
            subtitle: Text(
              [
                service.address.host,
                switch (service.canUseTools) {
                  true => l10n.assistantServiceToolsYes,
                  false => l10n.assistantServiceToolsNo,
                  null => l10n.assistantServiceNotTried,
                },
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: l10n.assistantServiceEdit,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: () => unawaited(
                    CustomServiceDialog.show(context, service: service),
                  ),
                ),
                IconButton(
                  tooltip: l10n.assistantServiceRemove,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  onPressed: () => unawaited(_remove(context, ref, service)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    CustomService service,
  ) async {
    final l10n = AppLocalizations.of(context)!;
    final services = ref.read(customServicesProvider.notifier);
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.assistantServiceRemoveAsk(service.name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.assistantServiceRemove),
          ),
        ],
      ),
    );
    if (sure ?? false) await services.remove(service.id);
  }
}
