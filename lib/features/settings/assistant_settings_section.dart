import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/settings_provider.dart';
import '../../l10n/generated/app_localizations.dart';
import 'ai_permissions_section.dart';
import 'assistant_source_row.dart';
import 'custom_services_section.dart';
import 'old_model_row.dart';

/// Settings for the assistant: whether it is shown, which model answers and
/// what a service on the internet may do.
class AssistantSettingsSection extends ConsumerWidget {
  const AssistantSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          key: const ValueKey('assistant-enabled'),
          dense: true,
          visualDensity: VisualDensity.compact,
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.assistantSettingsEnable),
          subtitle: Text(l10n.assistantSettingsEnableHint),
          value: settings.assistantEnabled,
          onChanged: (value) => unawaited(notifier.setAssistantEnabled(value)),
        ),
        if (settings.assistantEnabled) ...const [
          AssistantSourceRow(),
          AiPermissionsSection(),
          CustomServicesSection(),
        ],
        const OldModelRow(),
      ],
    );
  }
}
