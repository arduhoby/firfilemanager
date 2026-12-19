import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_backend.dart';
import '../../core/ai/ollama_backend.dart';
import '../../core/settings/settings_provider.dart';
import '../../l10n/generated/app_localizations.dart';

/// Which model answers: the app's own, or one Ollama has on this computer.
class AssistantSourceRow extends ConsumerWidget {
  const AssistantSourceRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final chosen = ref.watch(settingsProvider.select((s) => s.aiOllamaModel));
    final found = ref.watch(ollamaModelsProvider);
    final models = found.value ?? const <OllamaModel>[];
    return ListTile(
      key: const ValueKey('assistant-source'),
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.assistantSourceModel),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButton<String?>(
            key: const ValueKey('assistant-source-model'),
            isExpanded: true,
            value: chosen,
            items: [
              DropdownMenuItem(child: Text(l10n.assistantSourceOwn)),
              for (final model in models)
                DropdownMenuItem(
                  value: model.name,
                  // A model on the internet needs a permission of its own.
                  enabled: model.canUseTools && !model.runsInCloud,
                  child: _ModelName(model),
                ),
              // The chosen model stays visible while Ollama is closed.
              if (chosen != null && !models.any((m) => m.name == chosen))
                DropdownMenuItem(value: chosen, child: Text(chosen)),
            ],
            onChanged: (name) => unawaited(
              ref.read(settingsProvider.notifier).setAiOllamaModel(name),
            ),
          ),
          Text(
            found.isLoading
                ? l10n.assistantSourceLooking
                : found.value == null
                ? l10n.assistantSourceClosed
                : l10n.assistantSourceFound(models.length),
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ],
      ),
      trailing: IconButton(
        tooltip: l10n.assistantSourceRefresh,
        icon: const Icon(Icons.refresh, size: 18),
        onPressed: found.isLoading
            ? null
            : () => ref.invalidate(ollamaModelsProvider),
      ),
    );
  }
}

class _ModelName extends StatelessWidget {
  const _ModelName(this.model);

  final OllamaModel model;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final reason = model.runsInCloud
        ? l10n.assistantSourceCloud
        : model.canUseTools
        ? null
        : l10n.assistantSourceNoTools;
    return Text(
      reason == null ? model.name : '${model.name} ($reason)',
      overflow: TextOverflow.ellipsis,
      style: reason == null
          ? null
          : TextStyle(color: Theme.of(context).disabledColor),
    );
  }
}
