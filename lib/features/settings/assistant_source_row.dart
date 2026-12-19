import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_backend.dart';
import '../../core/ai/ai_service.dart';
import '../../core/ai/custom_service.dart';
import '../../core/ai/custom_service_store.dart';
import '../../core/ai/internet_backend.dart';
import '../../core/settings/settings_provider.dart';
import '../../l10n/generated/app_localizations.dart';
import 'ai_permission_dialog.dart';

/// Which model answers: the app's own, one a program on this computer has,
/// or a service the user added. One on the internet is only chosen after the
/// user allowed sending data to it.
class AssistantSourceRow extends ConsumerWidget {
  const AssistantSourceRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final chosen = ref.watch(settingsProvider.select((s) => s.aiModel));
    final found = {
      for (final service in AiService.programs)
        service: ref.watch(serviceModelsProvider(service)),
    };
    final models = {
      for (final MapEntry(key: service, value: answer) in found.entries)
        for (final model in answer.value?.models ?? const <ServiceModel>[])
          AiModelChoice(
            model.runsInCloud ? AiService.ollamaCloud : service,
            model.name,
          ): model,
    };
    final services = ref.watch(customServicesProvider).value;
    final looking = found.values.any((answer) => answer.isLoading);
    return ListTile(
      key: const ValueKey('assistant-source'),
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.assistantSourceModel),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButton<AiModelChoice?>(
            key: const ValueKey('assistant-source-model'),
            isExpanded: true,
            value: chosen,
            items: [
              DropdownMenuItem(child: Text(l10n.assistantSourceOwn)),
              for (final MapEntry(key: choice, value: model) in models.entries)
                DropdownMenuItem(
                  value: choice,
                  enabled: model.canUseTools,
                  child: _ModelName(choice.service, model),
                ),
              for (final service in services ?? const <CustomService>[])
                DropdownMenuItem(
                  value: AiModelChoice(AiService.internet, service.id),
                  child: Text(
                    '${service.name} · ${service.model}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              // The chosen model stays visible while its program is closed.
              if (chosen != null &&
                  !models.containsKey(chosen) &&
                  !(services ?? const <CustomService>[]).any(
                    (s) => _isChosen(s, chosen),
                  ))
                DropdownMenuItem(
                  value: chosen,
                  child: Text(
                    chosen.service != AiService.internet
                        ? '${chosen.model} · ${chosen.service.label}'
                        : services == null
                        ? '…'
                        : l10n.assistantSourceGone,
                  ),
                ),
            ],
            onChanged: (choice) => unawaited(_choose(context, ref, choice)),
          ),
          for (final MapEntry(key: service, value: answer) in found.entries)
            Text(
              answer.isLoading
                  ? l10n.assistantSourceLooking(service.label)
                  : _status(l10n, service, answer.value),
              style: Theme.of(context).textTheme.labelSmall,
            ),
        ],
      ),
      trailing: IconButton(
        tooltip: l10n.assistantSourceRefresh,
        icon: const Icon(Icons.refresh, size: 18),
        onPressed: looking ? null : () => ref.invalidate(serviceModelsProvider),
      ),
    );
  }
}

bool _isChosen(CustomService service, AiModelChoice choice) =>
    choice.service == AiService.internet && choice.model == service.id;

Future<void> _choose(
  BuildContext context,
  WidgetRef ref,
  AiModelChoice? choice,
) async {
  final settings = ref.read(settingsProvider.notifier);
  if (choice != null && choice.runsOnInternet) {
    final InternetSource source;
    if (choice.service == AiService.ollamaCloud) {
      source = InternetSource.ollamaCloud(choice.model);
    } else {
      final service = ref
          .read(customServicesProvider)
          .value
          ?.where((s) => _isChosen(s, choice))
          .firstOrNull;
      if (service == null) return;
      source = InternetSource.service(service);
    }
    if (!await askDataPermission(context, ref, source)) return;
  }
  await settings.setAiModel(choice);
}

String _status(AppLocalizations l10n, AiService service, ServiceModels? found) {
  final name = service.label;
  return switch (found?.state) {
    ServiceState.ready => l10n.assistantSourceFound(name, found!.models.length),
    ServiceState.needsKey => l10n.assistantSourceNeedsKey(name),
    ServiceState.unsupported => l10n.assistantSourceUnsupported(name),
    ServiceState.closed || null =>
      service == AiService.lmStudio
          ? l10n.assistantSourceLmStudioClosed
          : l10n.assistantSourceClosed(name),
  };
}

class _ModelName extends StatelessWidget {
  const _ModelName(this.service, this.model);

  final AiService service;
  final ServiceModel model;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final reason = !model.canUseTools
        ? l10n.assistantSourceNoTools
        : model.runsInCloud
        ? l10n.assistantSourceCloud
        : null;
    final name = '${model.label} · ${service.label}';
    return Text(
      reason == null ? name : '$name ($reason)',
      overflow: TextOverflow.ellipsis,
      style: model.canUseTools
          ? null
          : TextStyle(color: Theme.of(context).disabledColor),
    );
  }
}
