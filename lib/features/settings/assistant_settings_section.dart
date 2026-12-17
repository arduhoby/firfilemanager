import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/settings_provider.dart';
import '../../l10n/generated/app_localizations.dart';
import '../assistant/model_setup_tile.dart';

/// Settings for the assistant: whether it is shown, which model file it
/// runs and which llama-server program runs it.
class AssistantSettingsSection extends ConsumerWidget {
  const AssistantSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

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
        if (settings.assistantEnabled) ...[
          const ModelSetupTile(),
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
  });

  final String label;
  final String? path;
  final String emptyLabel;
  final String chooseLabel;
  final String resetLabel;
  final Future<void> Function() onChoose;
  final VoidCallback onReset;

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
              onPressed: onReset,
            ),
          TextButton(
            onPressed: () => unawaited(onChoose()),
            child: Text(chooseLabel),
          ),
        ],
      ),
    );
  }
}
