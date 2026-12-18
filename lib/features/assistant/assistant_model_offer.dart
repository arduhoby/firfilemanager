import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/llama_server_locator.dart';
import '../../core/settings/settings_provider.dart';
import '../../l10n/generated/app_localizations.dart' as gen;
import 'assistant_controller.dart';
import 'model_setup_controller.dart';
import 'model_setup_tile.dart';

/// Asks once, on the first start, whether to download the assistant's
/// model. Declining keeps the app as it was, without the assistant; the
/// settings can switch it on and download the model later.
class AssistantModelOffer extends ConsumerStatefulWidget {
  const AssistantModelOffer({
    required this.child,
    this.supported = true,
    super.key,
  });

  final Widget child;

  /// Whether this platform runs the model; the app passes
  /// [localAssistantSupported].
  final bool supported;

  @override
  ConsumerState<AssistantModelOffer> createState() =>
      _AssistantModelOfferState();
}

class _AssistantModelOfferState extends ConsumerState<AssistantModelOffer> {
  var _handled = false;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final phase = widget.supported
        ? ref.watch(modelSetupProvider.select((s) => s.phase))
        : null;
    if (!_handled &&
        widget.supported &&
        settings.loaded &&
        !settings.aiOfferAnswered &&
        phase != ModelSetupPhase.checking) {
      _handled = true;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_offer(settings, phase!)),
      );
    }
    return widget.child;
  }

  Future<void> _offer(SettingsState settings, ModelSetupPhase phase) async {
    final notifier = ref.read(settingsProvider.notifier);
    if (settings.assistantEnabled || phase == ModelSetupPhase.ready) {
      // Switched on already, or the installer brought the model.
      if (!settings.assistantEnabled) await notifier.setAssistantEnabled(true);
      await notifier.setAiOfferAnswered();
      return;
    }
    if (!mounted) return;
    final size = modelSizeLabel(
      ref.read(modelSetupEnvironmentProvider).source.size,
    );
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final l10n = gen.AppLocalizations.of(context)!;
        return AlertDialog(
          icon: const Icon(Icons.auto_awesome_outlined),
          title: Text(l10n.assistantOfferTitle),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Text(l10n.assistantOfferBody(size)),
          ),
          actions: [
            TextButton(
              key: const ValueKey('assistant-offer-skip'),
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.assistantOfferSkip),
            ),
            FilledButton(
              key: const ValueKey('assistant-offer-download'),
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(l10n.assistantOfferDownload),
            ),
          ],
        );
      },
    );
    await notifier.setAiOfferAnswered();
    if (accepted != true) return;
    await notifier.setAssistantEnabled(true);
    // The panel shows the download's progress.
    final assistant = ref.read(assistantControllerProvider.notifier);
    if (!ref.read(assistantControllerProvider).open) assistant.toggle();
    unawaited(ref.read(modelSetupProvider.notifier).download());
  }
}
