import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/model_download.dart';
import '../../l10n/generated/app_localizations.dart' as gen;
import 'model_setup_controller.dart';

/// "2.7 GB", "640 MB": sizes for the download text.
String modelSizeLabel(int bytes) {
  const mb = 1024 * 1024;
  const gb = mb * 1024;
  return bytes >= gb
      ? '${(bytes / gb).toStringAsFixed(1)} GB'
      : '${(bytes / mb).toStringAsFixed(0)} MB';
}

/// Whether the model is here, its download progress, and the buttons to
/// start, stop or retry it. Shown in the settings and in the assistant
/// panel while the model is missing.
class ModelSetupTile extends ConsumerWidget {
  const ModelSetupTile({super.key, this.showReady = true});

  /// Whether to say so when the model is ready; the panel hides it then.
  final bool showReady;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final setup = ref.watch(modelSetupProvider);
    final controller = ref.read(modelSetupProvider.notifier);
    final size = ref.watch(modelSetupEnvironmentProvider).source.size;
    final small = theme.textTheme.bodySmall;

    Widget row(IconData icon, String text, {Color? color, Widget? action}) =>
        Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text, style: small?.copyWith(color: color)),
            ),
            ?action,
          ],
        );

    final downloadButton = FilledButton.tonal(
      key: const ValueKey('assistant-model-download'),
      onPressed: () => unawaited(controller.download()),
      child: Text(
        setup.phase == ModelSetupPhase.failed
            ? l10n.assistantModelRetry
            : l10n.assistantModelDownload,
      ),
    );

    final child = switch (setup.phase) {
      ModelSetupPhase.checking => row(
        Icons.hourglass_empty,
        l10n.assistantModelChecking,
      ),
      ModelSetupPhase.ready =>
        showReady
            ? row(
                Icons.check_circle_outline,
                l10n.assistantModelReady,
                color: theme.colorScheme.primary,
              )
            : const SizedBox.shrink(),
      ModelSetupPhase.missing => row(
        Icons.download_outlined,
        l10n.assistantModelMissing(modelSizeLabel(size)),
        action: downloadButton,
      ),
      ModelSetupPhase.failed => row(
        Icons.error_outline,
        switch (setup.failure) {
          ModelDownloadFailure.integrity => l10n.assistantModelFailedIntegrity,
          ModelDownloadFailure.storage => l10n.assistantModelFailedStorage,
          _ => l10n.assistantModelFailedNetwork,
        },
        color: theme.colorScheme.error,
        action: downloadButton,
      ),
      ModelSetupPhase.downloading => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row(
            Icons.downloading_outlined,
            l10n.assistantModelDownloading(
              modelSizeLabel(setup.received),
              modelSizeLabel(setup.total),
            ),
            action: TextButton(
              key: const ValueKey('assistant-model-cancel'),
              onPressed: controller.cancel,
              child: Text(l10n.assistantModelCancel),
            ),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(value: setup.fraction),
          const SizedBox(height: 4),
          Text(
            l10n.assistantModelResumeNote,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: child,
    );
  }
}
