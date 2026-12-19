import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_backend.dart';
import '../../core/ai/ai_service.dart';
import '../../core/ai/custom_service.dart';
import '../../core/ai/custom_service_store.dart';
import '../../core/ai/internet_backend.dart';
import '../../core/platform/ai_program_locator.dart';
import '../../core/settings/settings_provider.dart';
import '../../l10n/generated/app_localizations.dart';
import '../assistant/model_setup_controller.dart';
import 'ai_permission_dialog.dart';

/// Which model answers: the app's own, one a program on this computer has,
/// or a service the user added. One on the internet is only chosen after the
/// user allowed sending data to it.
class AssistantSourceRow extends ConsumerStatefulWidget {
  const AssistantSourceRow({super.key});

  @override
  ConsumerState<AssistantSourceRow> createState() => _AssistantSourceRowState();
}

class _AssistantSourceRowState extends ConsumerState<AssistantSourceRow> {
  /// The program the user opened from here, until it answers.
  AiService? _opening;

  /// The program that did not answer after it was opened.
  AiService? _silent;

  static const _openingTries = 30;

  Future<void> _open(AiService service, String path) async {
    setState(() {
      _opening = service;
      _silent = null;
    });
    var answers = false;
    if (await ref.read(aiProgramLocatorProvider).open(path)) {
      for (var i = 0; i < _openingTries && !answers; i++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (!mounted) return;
        final found = await ref.refresh(serviceModelsProvider(service).future);
        answers = found.state != ServiceState.closed;
      }
    }
    if (!mounted) return;
    setState(() {
      _opening = null;
      _silent = answers ? null : service;
    });
  }

  @override
  Widget build(BuildContext context) {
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
    final own = ref.watch(
      modelSetupProvider.select((s) => s.phase == ModelSetupPhase.ready),
    );
    final locator = ref.watch(aiProgramLocatorProvider);
    final nothing =
        !looking &&
        !own &&
        services != null &&
        services.isEmpty &&
        !models.values.any((model) => model.canUseTools);
    final small = Theme.of(context).textTheme.labelSmall;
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
            hint: Text(l10n.assistantSourceNone),
            items: [
              if (own) DropdownMenuItem(child: Text(l10n.assistantSourceOwn)),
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
            _ProgramStatus(
              text: _opening == service
                  ? l10n.assistantSourceOpening(service.label)
                  : answer.isLoading
                  ? l10n.assistantSourceLooking(service.label)
                  : _silent == service
                  ? l10n.assistantSourceNotOpened(service.label)
                  : _status(
                      l10n,
                      service,
                      answer.value,
                      installed: locator.locate(service) != null,
                    ),
              // LM Studio's server has to be started inside it.
              onOpen: switch (locator.locate(service)) {
                final path?
                    when service == AiService.ollama &&
                        _opening == null &&
                        !answer.isLoading &&
                        answer.value?.state == ServiceState.closed =>
                  () => unawaited(_open(service, path)),
                _ => null,
              },
            ),
          if (nothing)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(l10n.assistantSourceGuide, style: small),
            ),
        ],
      ),
      trailing: IconButton(
        tooltip: l10n.assistantSourceRefresh,
        icon: const Icon(Icons.refresh, size: 18),
        onPressed: looking || _opening != null
            ? null
            : () {
                setState(() => _silent = null);
                ref.invalidate(serviceModelsProvider);
              },
      ),
    );
  }
}

/// One line per program, with a button to open it while it is closed.
class _ProgramStatus extends StatelessWidget {
  const _ProgramStatus({required this.text, this.onOpen});

  final String text;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final line = Text(text, style: Theme.of(context).textTheme.labelSmall);
    if (onOpen == null) return line;
    return Row(
      children: [
        Flexible(child: line),
        TextButton(
          key: const ValueKey('assistant-source-open'),
          onPressed: onOpen,
          child: Text(AppLocalizations.of(context)!.assistantSourceOpen),
        ),
      ],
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

String _status(
  AppLocalizations l10n,
  AiService service,
  ServiceModels? found, {
  required bool installed,
}) {
  final name = service.label;
  return switch (found?.state) {
    ServiceState.ready => l10n.assistantSourceFound(name, found!.models.length),
    ServiceState.needsKey => l10n.assistantSourceNeedsKey(name),
    ServiceState.unsupported => l10n.assistantSourceUnsupported(name),
    ServiceState.closed || null => switch ((service, installed)) {
      (AiService.lmStudio, true) => l10n.assistantSourceLmStudioServerOff,
      (AiService.lmStudio, false) => l10n.assistantSourceLmStudioClosed,
      (_, true) => l10n.assistantSourceInstalled(name),
      (_, false) => l10n.assistantSourceClosed(name),
    },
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
