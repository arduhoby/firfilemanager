import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/settings_provider.dart';
import '../../l10n/generated/app_localizations.dart';
import '../assistant/model_setup_controller.dart';
import 'ai_permissions_section.dart';
import 'assistant_source_row.dart';
import 'custom_services_section.dart';

/// Settings for the assistant: whether it is shown, which model file it
/// runs and which llama-server program runs it.
class AssistantSettingsSection extends ConsumerWidget {
  const AssistantSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final phase = ref.watch(modelSetupProvider.select((s) => s.phase));
    final downloading = phase == ModelSetupPhase.downloading;
    final missing = phase == ModelSetupPhase.missing;

    Future<String?> pickFile({List<String>? extensions}) async {
      final result = await FilePicker.platform.pickFiles(
        type: extensions == null ? FileType.any : FileType.custom,
        allowedExtensions: extensions,
      );
      return result?.files.single.path;
    }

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
        // What follows is about the app's own model, for those who have it.
        if (settings.assistantEnabled &&
            settings.aiModel == null &&
            (phase == ModelSetupPhase.ready ||
                settings.aiModelPath != null ||
                settings.aiModelFolder != null)) ...[
          _PathRow(
            key: const ValueKey('assistant-model-folder'),
            label: l10n.assistantSettingsModelFolder,
            path: settings.aiModelFolder,
            emptyLabel: l10n.assistantSettingsAppFolder,
            chooseLabel: l10n.assistantSettingsChoose,
            resetLabel: l10n.assistantSettingsReset,
            // A download in progress keeps its folder.
            enabled: !downloading,
            onChoose: () async {
              final path = await FilePicker.platform.getDirectoryPath();
              if (path != null) await notifier.setAiModelFolder(path);
            },
            onReset: () => unawaited(notifier.setAiModelFolder(null)),
          ),
          if (settings.aiModelFolder != null && missing)
            Text(
              l10n.assistantSettingsFolderNote,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          _PathRow(
            key: const ValueKey('assistant-model'),
            label: l10n.assistantSettingsModel,
            path: settings.aiModelPath,
            emptyLabel: l10n.assistantSettingsDefault,
            chooseLabel: l10n.assistantSettingsChoose,
            resetLabel: l10n.assistantSettingsReset,
            onChoose: () async {
              final path = await pickFile(extensions: const ['gguf']);
              if (path != null) await notifier.setAiModelPath(path);
            },
            onReset: () => unawaited(notifier.setAiModelPath(null)),
          ),
          _PathRow(
            key: const ValueKey('assistant-server'),
            label: l10n.assistantSettingsServer,
            path: settings.aiServerPath,
            emptyLabel: l10n.assistantSettingsAuto,
            chooseLabel: l10n.assistantSettingsChoose,
            resetLabel: l10n.assistantSettingsReset,
            onChoose: () async {
              final path = await pickFile();
              if (path != null) await notifier.setAiServerPath(path);
            },
            onReset: () => unawaited(notifier.setAiServerPath(null)),
          ),
        ],
      ],
    );
  }
}

class _PathRow extends StatelessWidget {
  const _PathRow({
    super.key,
    required this.label,
    required this.path,
    required this.emptyLabel,
    required this.chooseLabel,
    required this.resetLabel,
    required this.onChoose,
    required this.onReset,
    this.enabled = true,
  });

  final String label;
  final String? path;
  final String emptyLabel;
  final String chooseLabel;
  final String resetLabel;
  final Future<void> Function() onChoose;
  final VoidCallback onReset;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = path;
    return ListTile(
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      subtitle: Text(
        value ?? emptyLabel,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value != null)
            IconButton(
              tooltip: resetLabel,
              icon: const Icon(Icons.restart_alt, size: 18),
              onPressed: enabled ? onReset : null,
            ),
          TextButton(
            onPressed: enabled ? () => unawaited(onChoose()) : null,
            child: Text(chooseLabel),
          ),
        ],
      ),
    );
  }
}
