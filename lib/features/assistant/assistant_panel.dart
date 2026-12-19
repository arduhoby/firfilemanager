import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_exception.dart';
import '../../core/ai/custom_service.dart';
import '../../core/ai/internet_backend.dart';
import '../../core/settings/settings_provider.dart';
import '../../core/storage/models/file_entry.dart';
import '../../core/storage/storage_provider.dart';
import '../../core/theme/fir_colors.dart';
import '../../l10n/generated/app_localizations.dart' as gen;
import '../settings/assistant_source_row.dart';
import '../settings/custom_service_dialog.dart';
import 'assistant_controller.dart';
import 'assistant_error_report.dart';
import 'assistant_connection_cards.dart';
import 'assistant_job_cards.dart';
import 'assistant_package_cards.dart';
import 'assistant_planner.dart';
import 'assistant_settings_text.dart';
import 'assistant_task_cards.dart';
import 'model_setup_controller.dart';

/// The assistant beside the panels: the conversation, the proposals waiting
/// for approval, and the question field. Hidden when the assistant is off
/// or closed.
class AssistantSidePanel extends ConsumerWidget {
  const AssistantSidePanel({super.key});

  static const width = 340.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(
      settingsProvider.select((s) => s.assistantEnabled),
    );
    final open = ref.watch(assistantControllerProvider.select((s) => s.open));
    if (!enabled || !open) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = FirColors.of(theme);
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, 4, 14),
      child: SizedBox(
        width: width,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.floatingSurface.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: colors.hairline, width: 0.5),
              ),
              // The shell maps Delete, F5, Tab and Ctrl+C/V/X/A to file
              // operations. Typing in the panel must never reach them: the
              // text shortcuts are installed again here, nearer the field
              // than the shell's, and the shell's other keys stop here.
              child: const DefaultTextEditingShortcuts(
                child: Shortcuts(
                  shortcuts: shellKeysStoppedWhileTyping,
                  child: Column(
                    children: [
                      _Header(),
                      _SourceLine(),
                      _ModelNotice(),
                      Divider(height: 1),
                      Expanded(child: _Conversation()),
                      Divider(height: 1),
                      _QuestionField(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final controller = ref.read(assistantControllerProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      child: Row(
        children: [
          Icon(
            Icons.auto_awesome_outlined,
            size: 18,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(l10n.assistantTitle, style: theme.textTheme.titleSmall),
          ),
          IconButton(
            tooltip: l10n.assistantClear,
            icon: const Icon(Icons.delete_sweep_outlined, size: 18),
            onPressed: controller.clear,
          ),
          IconButton(
            tooltip: l10n.assistantClose,
            icon: const Icon(Icons.close, size: 18),
            onPressed: controller.close,
          ),
        ],
      ),
    );
  }
}

/// Which model answers and where the questions go.
class _SourceLine extends ConsumerWidget {
  const _SourceLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final choice = ref.watch(settingsProvider.select((s) => s.aiModel));
    final source = ref.watch(internetSourceProvider).value;
    final address = source?.address;
    final String text;
    if (choice == null) {
      final own = ref.watch(
        modelSetupProvider.select((s) => s.phase == ModelSetupPhase.ready),
      );
      text = own
          ? '${l10n.assistantSourceOwn} · ${l10n.assistantPlaceHere}'
          : l10n.assistantSourceNone;
    } else if (!choice.runsOnInternet) {
      text =
          '${choice.model} · ${choice.service.label} · '
          '${l10n.assistantPlaceHere}';
    } else if (source == null) {
      text = l10n.assistantSourceGone;
    } else {
      final place = address != null && isOnThisComputer(address)
          ? l10n.assistantPlaceHere
          : address != null && isOnLocalNetwork(address)
          ? l10n.assistantPlaceNetwork
          : l10n.assistantPlaceInternet;
      text = '${source.name} · $place · ${source.model}';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          key: const ValueKey('assistant-source-line'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

/// Asks whether a model on the internet may act on this computer.
class _PermissionCard extends ConsumerWidget {
  const _PermissionCard({required this.item});

  final AssistantPermissionItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = gen.AppLocalizations.of(context)!;
    final name = item.source.name;
    if (item.answer case final answer?) {
      return _Notice(
        icon: Icons.privacy_tip_outlined,
        text: switch (answer) {
          PermissionAnswer.once => l10n.assistantActionsOnceGiven(name),
          PermissionAnswer.always => l10n.assistantActionsAlwaysGiven(name),
          PermissionAnswer.no => l10n.assistantActionsNotGiven(name),
        },
      );
    }
    void reply(PermissionAnswer answer) => unawaited(
      ref
          .read(assistantControllerProvider.notifier)
          .answerPermission(item.id, answer),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Notice(
          icon: Icons.privacy_tip_outlined,
          text: l10n.assistantActionsAsk(name),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 4,
          children: [
            TextButton(
              key: const ValueKey('assistant-actions-no'),
              onPressed: () => reply(PermissionAnswer.no),
              child: Text(l10n.assistantActionsNo),
            ),
            TextButton(
              key: const ValueKey('assistant-actions-always'),
              onPressed: () => reply(PermissionAnswer.always),
              child: Text(l10n.assistantActionsAlways),
            ),
            FilledButton(
              key: const ValueKey('assistant-actions-once'),
              onPressed: () => reply(PermissionAnswer.once),
              child: Text(l10n.assistantActionsOnce),
            ),
          ],
        ),
      ],
    );
  }
}

/// The choice of a model, while there is none to answer.
class _ModelNotice extends ConsumerWidget {
  const _ModelNotice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(settingsProvider.select((s) => s.aiModel)) != null) {
      return const SizedBox.shrink();
    }
    final phase = ref.watch(modelSetupProvider.select((s) => s.phase));
    if (phase == ModelSetupPhase.ready || phase == ModelSetupPhase.checking) {
      return const SizedBox.shrink();
    }
    final l10n = gen.AppLocalizations.of(context)!;
    return Flexible(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 0, 10, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AssistantSourceRow(),
            TextButton(
              key: const ValueKey('assistant-panel-add-service'),
              onPressed: () => unawaited(CustomServiceDialog.show(context)),
              child: Text(l10n.assistantServiceAdd),
            ),
          ],
        ),
      ),
    );
  }
}

class _Conversation extends ConsumerWidget {
  const _Conversation();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final state = ref.watch(assistantControllerProvider);
    if (state.items.isEmpty && !state.busy) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: Text(
            l10n.assistantEmpty,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    // Newest at the bottom, scrolled into view as items arrive.
    final items = state.items.reversed.toList();
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.all(12),
      itemCount: items.length + (state.busy ? 1 : 0),
      itemBuilder: (context, index) {
        if (state.busy && index == 0) return const _Thinking();
        final item = items[index - (state.busy ? 1 : 0)];
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: switch (item) {
            AssistantUserItem(:final text, :final kind) => _Bubble(
              text: text,
              mine: true,
              caption: kind == AssistantUserKind.explain
                  ? l10n.assistantExplainCaption
                  : null,
            ),
            AssistantReplyItem(:final text) => _Bubble(text: text),
            AssistantRefusalItem(:final refusal) => _Notice(
              icon: Icons.info_outline,
              text: refusalText(l10n, refusal),
              guidance: [
                if (refusal.suggestions.isNotEmpty)
                  l10n.assistantDidYouMean(refusal.suggestions.join(', ')),
                ?refusalHint(l10n, refusal.reason),
              ],
            ),
            AssistantErrorItem(:final code) => _Notice(
              icon: Icons.error_outline,
              text: errorText(l10n, code),
              error: true,
            ),
            AssistantPermissionItem() => _PermissionCard(item: item),
            AssistantProposalItem() => _ProposalCard(item: item),
            AssistantJobListItem(:final jobs) => AssistantJobListCard(
              jobs: jobs,
            ),
            AssistantReportItem(:final report, :final jobName) =>
              AssistantReportCard(report: report, jobName: jobName),
            AssistantConnectionListItem(:final connections) =>
              AssistantConnectionListCard(connections: connections),
            AssistantScanResultItem(:final services) => AssistantScanResultCard(
              services: services,
            ),
            AssistantTaskItem() => AssistantTaskCard(item: item),
            AssistantPackageListItem() => AssistantPackageListCard(item: item),
            AssistantCleanScanItem() => AssistantCleanScanCard(item: item),
          },
        );
      },
    );
  }
}

/// The shell's file shortcuts that are not text shortcuts; while a text
/// field has focus they do nothing.
const Map<ShortcutActivator, Intent> shellKeysStoppedWhileTyping = {
  SingleActivator(LogicalKeyboardKey.f5):
      DoNothingAndStopPropagationTextIntent(),
  SingleActivator(LogicalKeyboardKey.f6):
      DoNothingAndStopPropagationTextIntent(),
  SingleActivator(LogicalKeyboardKey.f8):
      DoNothingAndStopPropagationTextIntent(),
  SingleActivator(LogicalKeyboardKey.delete):
      DoNothingAndStopPropagationTextIntent(),
  SingleActivator(LogicalKeyboardKey.tab):
      DoNothingAndStopPropagationTextIntent(),
  SingleActivator(LogicalKeyboardKey.keyN, control: true):
      DoNothingAndStopPropagationTextIntent(),
  SingleActivator(LogicalKeyboardKey.keyR, control: true):
      DoNothingAndStopPropagationTextIntent(),
  SingleActivator(LogicalKeyboardKey.keyH, control: true):
      DoNothingAndStopPropagationTextIntent(),
};

String refusalText(gen.AppLocalizations l10n, AssistantRefusal refusal) {
  final detail = refusal.detail;
  return switch (refusal.reason) {
    AssistantRefusalReason.unknownTool => l10n.assistantRefusalUnknownTool(
      detail,
    ),
    AssistantRefusalReason.missingArgument =>
      l10n.assistantRefusalMissingArgument(detail),
    AssistantRefusalReason.notFound => l10n.assistantRefusalNotFound(detail),
    AssistantRefusalReason.notAFolder => l10n.assistantRefusalNotAFolder(
      detail,
    ),
    AssistantRefusalReason.remoteNotSupported => l10n.assistantRefusalRemote(
      detail,
    ),
    AssistantRefusalReason.mixedSources => l10n.assistantRefusalMixedSources,
    AssistantRefusalReason.alreadyExists => l10n.assistantRefusalAlreadyExists(
      detail,
    ),
    AssistantRefusalReason.invalidName => l10n.assistantRefusalInvalidName(
      detail,
    ),
    AssistantRefusalReason.invalidSchedule =>
      l10n.assistantRefusalInvalidSchedule(detail),
    AssistantRefusalReason.jobNotFound => l10n.assistantRefusalJobNotFound(
      detail,
    ),
    AssistantRefusalReason.jobNameTaken => l10n.assistantRefusalJobNameTaken(
      detail,
    ),
    AssistantRefusalReason.sameFolder => l10n.assistantRefusalSameFolder(
      detail,
    ),
    AssistantRefusalReason.unknownConnectionType =>
      l10n.assistantRefusalUnknownConnectionType(detail),
    AssistantRefusalReason.invalidAddress =>
      l10n.assistantRefusalInvalidAddress(detail),
    AssistantRefusalReason.invalidPort => l10n.assistantRefusalInvalidPort(
      detail,
    ),
    AssistantRefusalReason.connectionExists =>
      l10n.assistantRefusalConnectionExists(detail),
    AssistantRefusalReason.unknownSetting =>
      l10n.assistantRefusalUnknownSetting(detail),
    AssistantRefusalReason.invalidSettingValue =>
      l10n.assistantRefusalInvalidSettingValue(detail),
    AssistantRefusalReason.settingUnchanged =>
      l10n.assistantRefusalSettingUnchanged(detail),
    AssistantRefusalReason.emptySearch => l10n.assistantRefusalEmptySearch,
    AssistantRefusalReason.noPackageManager =>
      l10n.assistantRefusalNoPackageManager,
    AssistantRefusalReason.packageNotFound =>
      l10n.assistantRefusalPackageNotFound(detail),
    AssistantRefusalReason.alreadyInstalled =>
      l10n.assistantRefusalAlreadyInstalled(detail),
    AssistantRefusalReason.noMole => l10n.assistantRefusalNoMole,
    AssistantRefusalReason.appNotFound => l10n.assistantRefusalAppNotFound(
      detail,
    ),
    AssistantRefusalReason.appAmbiguous => l10n.assistantRefusalAppAmbiguous(
      detail,
    ),
    AssistantRefusalReason.archiveNotLocal =>
      l10n.assistantRefusalArchiveNotLocal(detail),
    AssistantRefusalReason.nothingToArchive =>
      l10n.assistantRefusalNothingToArchive,
    AssistantRefusalReason.notAnArchive => l10n.assistantRefusalNotAnArchive(
      detail,
    ),
    AssistantRefusalReason.cannotDelete => l10n.assistantRefusalCannotDelete,
    AssistantRefusalReason.needsPassword => l10n.assistantRefusalNeedsPassword,
  };
}

/// What to do instead, where the reason's own text does not already say.
String? refusalHint(
  gen.AppLocalizations l10n,
  AssistantRefusalReason reason,
) => switch (reason) {
  AssistantRefusalReason.unknownTool => l10n.assistantHintUnknownTool,
  AssistantRefusalReason.missingArgument => l10n.assistantHintMissingArgument,
  AssistantRefusalReason.notFound => l10n.assistantHintNotFound,
  AssistantRefusalReason.notAFolder => l10n.assistantHintNotAFolder,
  AssistantRefusalReason.mixedSources => l10n.assistantHintMixedSources,
  AssistantRefusalReason.alreadyExists => l10n.assistantHintAlreadyExists,
  AssistantRefusalReason.invalidName => l10n.assistantHintInvalidName,
  AssistantRefusalReason.jobNotFound => l10n.assistantHintJobNotFound,
  AssistantRefusalReason.jobNameTaken => l10n.assistantHintJobNameTaken,
  AssistantRefusalReason.sameFolder => l10n.assistantHintSameFolder,
  AssistantRefusalReason.invalidAddress => l10n.assistantHintInvalidAddress,
  AssistantRefusalReason.connectionExists => l10n.assistantHintConnectionExists,
  AssistantRefusalReason.invalidSettingValue =>
    l10n.assistantHintInvalidSettingValue,
  AssistantRefusalReason.packageNotFound => l10n.assistantHintPackageNotFound,
  AssistantRefusalReason.appNotFound => l10n.assistantHintAppNotFound,
  AssistantRefusalReason.archiveNotLocal => l10n.assistantHintArchiveNotLocal,
  AssistantRefusalReason.nothingToArchive => l10n.assistantHintNothingToArchive,
  AssistantRefusalReason.notAnArchive => l10n.assistantHintNotAnArchive,
  AssistantRefusalReason.cannotDelete => l10n.assistantHintCannotDelete,
  AssistantRefusalReason.needsPassword => l10n.assistantHintNeedsPassword,
  // These reasons already say what to do.
  AssistantRefusalReason.remoteNotSupported ||
  AssistantRefusalReason.invalidSchedule ||
  AssistantRefusalReason.unknownConnectionType ||
  AssistantRefusalReason.invalidPort ||
  AssistantRefusalReason.unknownSetting ||
  AssistantRefusalReason.settingUnchanged ||
  AssistantRefusalReason.emptySearch ||
  AssistantRefusalReason.noPackageManager ||
  AssistantRefusalReason.alreadyInstalled ||
  AssistantRefusalReason.noMole ||
  AssistantRefusalReason.appAmbiguous => null,
};

String errorText(gen.AppLocalizations l10n, AiErrorCode code) => switch (code) {
  AiErrorCode.modelMissing => l10n.assistantErrorModelMissing,
  AiErrorCode.serverMissing => l10n.assistantErrorServerMissing,
  AiErrorCode.startFailed => l10n.assistantErrorStartFailed,
  AiErrorCode.timeout => l10n.assistantErrorTimeout,
  AiErrorCode.serverError => l10n.assistantErrorServer,
  AiErrorCode.unreachable => l10n.assistantErrorUnreachable,
  AiErrorCode.dataNotAllowed => l10n.assistantErrorDataNotAllowed,
  AiErrorCode.actionsNotAllowed => l10n.assistantErrorActionsNotAllowed,
  AiErrorCode.keyRejected => l10n.assistantErrorKeyRejected,
  AiErrorCode.outOfCredit => l10n.assistantErrorOutOfCredit,
  AiErrorCode.rateLimited => l10n.assistantErrorRateLimited,
  AiErrorCode.refused => l10n.assistantErrorRefused,
  AiErrorCode.modelRemoved => l10n.assistantErrorModelRemoved,
  AiErrorCode.tooLong => l10n.assistantErrorTooLong,
  AiErrorCode.contextTooSmall => l10n.assistantErrorContextTooSmall,
  AiErrorCode.emptyAnswer => l10n.assistantErrorEmpty,
  AiErrorCode.cancelled => l10n.assistantErrorCancelled,
};

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, this.mine = false, this.caption});

  final String text;
  final bool mine;

  /// A line above the text, such as for an error to explain.
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 280),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: mine
                ? scheme.primaryContainer
                : scheme.surfaceContainerHighest.withValues(alpha: 0.7),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (caption != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      caption!,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: mine
                            ? scheme.onPrimaryContainer
                            : scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                SelectableText(
                  text,
                  style:
                      (caption != null
                              ? theme.textTheme.bodySmall
                              : theme.textTheme.bodyMedium)
                          ?.copyWith(
                            color: mine
                                ? scheme.onPrimaryContainer
                                : scheme.onSurface,
                          ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.text,
    this.error = false,
    this.guidance = const [],
  });

  final IconData icon;
  final String text;
  final bool error;

  /// What the user can do instead, one line each.
  final List<String> guidance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = error
        ? theme.colorScheme.error
        : theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: theme.textTheme.bodySmall?.copyWith(color: color),
              ),
              for (final line in guidance)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lightbulb_outline,
                        size: 14,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(line, style: theme.textTheme.bodySmall),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Thinking extends StatelessWidget {
  const _Thinking();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          Text(
            gen.AppLocalizations.of(context)!.assistantThinking,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// What will happen, in full, with the approve and decline buttons. The
/// whole path is shown, not just the name, because the model may have
/// guessed the folder.
class _ProposalCard extends ConsumerWidget {
  const _ProposalCard({required this.item});

  final AssistantProposalItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final controller = ref.read(assistantControllerProvider.notifier);
    final proposal = item.proposal;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final (icon, title, rows) = switch (proposal) {
      TransferProposal(:final isMove) => (
        isMove ? Icons.drive_file_move_outline : Icons.copy_outlined,
        isMove ? l10n.assistantProposalMove : l10n.assistantProposalCopy,
        [
          for (final entry in proposal.sources)
            (l10n.assistantFieldSource, _where(proposal.sourceProvider, entry)),
          (
            l10n.assistantFieldTarget,
            _place(proposal.destProvider, proposal.destPath),
          ),
        ],
      ),
      RenameProposal() => (
        Icons.edit_outlined,
        l10n.assistantProposalRename,
        [
          (
            l10n.assistantFieldSource,
            _where(proposal.provider, proposal.entry),
          ),
          (l10n.assistantFieldNewName, proposal.newName),
        ],
      ),
      CreateFolderProposal() => (
        Icons.create_new_folder_outlined,
        l10n.assistantProposalCreateFolder,
        [
          (
            l10n.assistantFieldLocation,
            _place(proposal.provider, proposal.parentPath),
          ),
          (l10n.assistantFieldNewName, proposal.name),
        ],
      ),
      CompressProposal(:final provider, :final sources, :final excluded) => (
        Icons.folder_zip_outlined,
        l10n.assistantProposalCompress,
        [
          (
            l10n.assistantFieldSource,
            [
              for (final entry in sources.take(8)) _where(provider, entry),
              if (sources.length > 8)
                l10n.assistantMoreFiles('${sources.length - 8}'),
            ].join('\n'),
          ),
          if (excluded.isNotEmpty)
            (l10n.assistantFieldExcluded, excluded.join(', ')),
          (
            l10n.assistantFieldArchive,
            _place(
              provider,
              provider.joinPath(proposal.destPath, proposal.fileName),
            ),
          ),
        ],
      ),
      ExtractProposal(:final provider, :final archive) => (
        Icons.unarchive_outlined,
        l10n.assistantProposalExtract,
        [
          (l10n.assistantFieldArchive, _where(provider, archive)),
          (l10n.assistantFieldTarget, _place(provider, proposal.destPath)),
        ],
      ),
      SaveSyncJobProposal() => (
        Icons.event_repeat_outlined,
        l10n.assistantProposalSaveJob,
        [
          (l10n.assistantFieldName, proposal.name),
          (
            l10n.assistantFieldSource,
            _place(proposal.sourceProvider, proposal.sourcePath),
          ),
          (
            l10n.assistantFieldTarget,
            _place(proposal.destinationProvider, proposal.destinationPath),
          ),
          (
            l10n.assistantFieldSchedule,
            scheduleText(l10n, proposal.schedule, locale),
          ),
        ],
      ),
      ConnectionDraftProposal(:final draft) => (
        Icons.lan_outlined,
        l10n.assistantProposalConnection,
        [
          (l10n.assistantFieldName, draft.name),
          (l10n.assistantFieldType, connectionTypeLabel(draft.type)),
          if (connectionAddress(draft) case final address
              when address.isNotEmpty)
            (l10n.assistantFieldAddress, address),
          if (draft.username case final user?) (l10n.assistantFieldUser, user),
          if (draft.type.requiresHost && draft.defaultPath != '/')
            (l10n.assistantFieldFolder, draft.defaultPath),
        ],
      ),
      SettingProposal(:final change) => (
        Icons.tune,
        l10n.assistantProposalSetting,
        [
          (l10n.assistantFieldSetting, settingLabel(l10n, change.setting)),
          (
            l10n.assistantFieldNow,
            settingValueText(l10n, change.setting, change.current),
          ),
          (
            l10n.assistantFieldNew,
            settingValueText(l10n, change.setting, change.value),
          ),
        ],
      ),
      InstallPackageProposal(:final package, :final command) => (
        Icons.download_for_offline_outlined,
        l10n.assistantProposalInstall,
        [
          (l10n.assistantFieldProgram, '${package.name} (${package.id})'),
          if (package.description case final about?)
            (l10n.assistantFieldAbout, about),
          if (package.version case final version?)
            (l10n.assistantFieldVersion, version),
          (l10n.assistantFieldCommand, command.join(' ')),
        ],
      ),
      CleanProposal(:final preview) => (
        Icons.cleaning_services_outlined,
        l10n.assistantProposalClean,
        [
          if (preview.potential case final space?)
            (l10n.assistantFieldSpace, space),
          (l10n.assistantFieldItems, '${preview.items.length}'),
        ],
      ),
      UninstallAppProposal(:final preview) => (
        Icons.delete_sweep_outlined,
        l10n.assistantProposalUninstall,
        [
          (l10n.assistantFieldApp, preview.app.name),
          if (preview.total ?? preview.app.size case final size?)
            (l10n.assistantFieldSpace, size),
          (
            l10n.assistantFieldFiles,
            [
              for (final (path, size) in preview.files.take(8))
                size == null ? path : '$path ($size)',
              if (preview.files.length > 8)
                l10n.assistantMoreFiles('${preview.files.length - 8}'),
            ].join('\n'),
          ),
        ],
      ),
      ScanNetworkProposal() => (
        Icons.radar_outlined,
        l10n.assistantProposalScan,
        <(String, String)>[],
      ),
      RunSyncJobProposal(:final job) => (
        Icons.play_circle_outline,
        l10n.assistantProposalRunJob,
        [
          (l10n.assistantFieldName, job.name),
          (l10n.assistantFieldSource, job.source.path),
          (l10n.assistantFieldTarget, job.destination.path),
        ],
      ),
    };
    final pending = item.status == ProposalStatus.pending;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: pending ? scheme.primary : scheme.outlineVariant,
          width: pending ? 1.2 : 0.8,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text(title, style: theme.textTheme.titleSmall),
              ],
            ),
            const SizedBox(height: 8),
            for (final (label, value) in rows)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 64,
                      child: Text(
                        label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SelectableText(
                        value,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            if (_note(l10n, proposal) case final note? when pending)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  note,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (proposal is SaveSyncJobProposal && pending)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  l10n.assistantSaveJobNote,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            if (proposal is TransferProposal && pending)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  l10n.assistantKeepBothNote,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            switch (item.status) {
              ProposalStatus.pending => Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => controller.decline(item.id),
                    child: Text(l10n.assistantDecline),
                  ),
                  const SizedBox(width: 8),
                  if (proposal case ConnectionDraftProposal(:final draft))
                    FilledButton(
                      key: const ValueKey('assistant-open-form'),
                      onPressed: () async {
                        if (!controller.checkPermission(item.id)) return;
                        final saved = await openConnectionForm(context, draft);
                        controller.connectionFormClosed(
                          item.id,
                          saved: saved != null,
                        );
                      },
                      child: Text(l10n.assistantOpenForm),
                    )
                  else
                    FilledButton(
                      onPressed: () => unawaited(controller.approve(item.id)),
                      child: Text(l10n.assistantApprove),
                    ),
                ],
              ),
              ProposalStatus.running => _Status(
                text: l10n.assistantStatusRunning,
                busy: true,
              ),
              ProposalStatus.done => Row(
                children: [
                  Expanded(
                    child: _Status(
                      text: switch (proposal) {
                        ConnectionDraftProposal() =>
                          l10n.assistantConnectionSaved,
                        InstallPackageProposal() => l10n.assistantInstallDone,
                        CleanProposal() => l10n.assistantCleanDone,
                        UninstallAppProposal() => l10n.assistantUninstallDone,
                        _ => l10n.assistantStatusDone,
                      },
                      color: FirColors.of(theme).success,
                      icon: Icons.check_circle_outline,
                    ),
                  ),
                  if (repeatableFolder(proposal) case final folder?)
                    TextButton.icon(
                      key: const ValueKey('assistant-make-job'),
                      onPressed: () => controller.suggest(
                        l10n.assistantMakeJobDraft(folder.$1, folder.$2),
                      ),
                      icon: const Icon(Icons.event_repeat_outlined, size: 18),
                      label: Text(l10n.assistantMakeJob),
                    ),
                ],
              ),
              ProposalStatus.failed => Row(
                children: [
                  Expanded(
                    child: _Status(
                      text: l10n.assistantStatusFailed(item.error ?? ''),
                      color: scheme.error,
                      icon: Icons.error_outline,
                    ),
                  ),
                  if (item.error case final error? when error.isNotEmpty)
                    TextButton.icon(
                      key: ValueKey('assistant-explain-${item.id}'),
                      onPressed: () => unawaited(
                        controller.explain(
                          AssistantErrorReport(
                            message: error,
                            operation: title,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.help_outline, size: 18),
                      label: Text(l10n.assistantExplainFailure),
                    ),
                ],
              ),
              ProposalStatus.declined => _Status(
                text: l10n.assistantStatusDeclined,
                icon: Icons.block,
              ),
            },
            if (item.output.isNotEmpty && item.status != ProposalStatus.done)
              InstallOutput(lines: item.output),
          ],
        ),
      ),
    );
  }

  /// What the user should know before approving, if anything.
  static String? _note(gen.AppLocalizations l10n, AssistantProposal proposal) =>
      switch (proposal) {
        ConnectionDraftProposal(:final draft) =>
          draft.type.requiresHost
              ? l10n.assistantConnectionPasswordNote
              : l10n.assistantConnectionCloudNote,
        ScanNetworkProposal() => l10n.assistantScanNote,
        CleanProposal(:final preview) => [
          l10n.assistantCleanNote,
          if (preview.systemSkipped) l10n.assistantCleanSystemSkipped,
        ].join(' '),
        UninstallAppProposal() => l10n.assistantUninstallNote,
        InstallPackageProposal(:final manager, :final package) => [
          l10n.assistantInstallNote(manager.name),
          if (package.needsAdmin) l10n.assistantInstallAdminNote,
        ].join(' '),
        _ => null,
      };

  static String _where(StorageProvider provider, FileEntry entry) =>
      _place(provider, entry.path);

  /// The path, with the connection's name when it is not this computer.
  static String _place(StorageProvider provider, String path) =>
      provider.profile == null ? path : '${provider.displayName}: $path';
}

/// The folder a finished copy put somewhere, as (source, copy), when the
/// copy can be repeated as a saved job: one folder, copied, not moved.
(String, String)? repeatableFolder(AssistantProposal proposal) {
  if (proposal case TransferProposal(
    isMove: false,
    :final sources,
    :final destProvider,
    :final destPath,
  ) when sources.length == 1 && sources.single.isDirectory) {
    final folder = sources.single;
    return (folder.path, destProvider.joinPath(destPath, folder.name));
  }
  return null;
}

class _Status extends StatelessWidget {
  const _Status({required this.text, this.color, this.icon, this.busy = false});

  final String text;
  final Color? color;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = color ?? theme.colorScheme.onSurfaceVariant;
    return Row(
      children: [
        if (busy)
          const SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else if (icon != null)
          Icon(icon, size: 16, color: tint),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(color: tint),
          ),
        ),
      ],
    );
  }
}

class _QuestionField extends ConsumerStatefulWidget {
  const _QuestionField();

  @override
  ConsumerState<_QuestionField> createState() => _QuestionFieldState();
}

class _QuestionFieldState extends ConsumerState<_QuestionField> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // A suggested request, such as "Save as a job", lands here to be
    // finished and sent by the user.
    ref.listenManual(assistantControllerProvider.select((s) => s.draft), (
      _,
      draft,
    ) {
      if (draft == null) return;
      _text
        ..text = draft
        ..selection = TextSelection.collapsed(offset: draft.length);
      _focus.requestFocus();
      // Not during a build: the field may be building right now.
      scheduleMicrotask(
        () => ref.read(assistantControllerProvider.notifier).draftTaken(),
      );
    }, fireImmediately: true);
  }

  void _send() {
    final question = _text.text;
    if (question.trim().isEmpty) return;
    _text.clear();
    unawaited(ref.read(assistantControllerProvider.notifier).send(question));
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = gen.AppLocalizations.of(context)!;
    final busy = ref.watch(assistantControllerProvider.select((s) => s.busy));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      child: Row(
        children: [
          Expanded(
            // The panel's own shortcuts (F5, Delete, Tab) must not fire
            // while typing a question.
            child: Shortcuts(
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.enter): _SendIntent(),
              },
              child: Actions(
                actions: {
                  _SendIntent: CallbackAction<_SendIntent>(
                    onInvoke: (_) {
                      if (!busy) _send();
                      return null;
                    },
                  ),
                },
                child: TextField(
                  key: const ValueKey('assistant-question'),
                  controller: _text,
                  focusNode: _focus,
                  autofocus: true,
                  minLines: 1,
                  maxLines: 4,
                  decoration: InputDecoration(
                    hintText: l10n.assistantInputHint,
                    isDense: true,
                    border: InputBorder.none,
                  ),
                ),
              ),
            ),
          ),
          if (busy)
            IconButton(
              key: const ValueKey('assistant-stop'),
              tooltip: l10n.assistantStop,
              icon: const Icon(Icons.stop_circle_outlined, size: 20),
              onPressed: () =>
                  ref.read(assistantControllerProvider.notifier).stopAsking(),
            )
          else
            IconButton(
              tooltip: l10n.assistantSend,
              icon: const Icon(Icons.send_rounded, size: 20),
              onPressed: _send,
            ),
        ],
      ),
    );
  }
}

class _SendIntent extends Intent {
  const _SendIntent();
}
