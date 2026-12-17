import 'dart:async';
import 'dart:math' as math;

import 'package:filesize/filesize.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/icons/item_icons.dart';
import '../../../core/settings/settings_provider.dart';
import '../../../core/storage/models/transfer_progress.dart';
import '../../../core/theme/fir_colors.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../connections/connection_repository.dart';
import '../../file_operations/file_operations_service.dart';
import '../../file_operations/operation_manager/operation_job.dart';
import 'progress_stage_text.dart';

/// One end of an operation's route: a drive or connection as the user sees
/// it in the sidebar, with the icon they chose for it.
@immutable
class OperationRouteEnd {
  const OperationRouteEnd({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;
}

@immutable
class OperationRoute {
  const OperationRoute({required this.source, this.target});

  final OperationRouteEnd source;

  /// Null for work that stays in one place (delete).
  final OperationRouteEnd? target;
}

/// The scheduler's jobs, starting with the current list.
final operationJobsProvider = StreamProvider<List<OperationJobSnapshot>>((
  ref,
) async* {
  final service = ref.watch(fileOperationsServiceProvider.notifier);
  yield service.operationSnapshot;
  yield* service.operationSnapshots;
});

OperationType? _jobTypeFor(TransferOperation operation) => switch (operation) {
  TransferOperation.copy => OperationType.copy,
  TransferOperation.move => OperationType.move,
  TransferOperation.delete => OperationType.delete,
  TransferOperation.sync => OperationType.synchronize,
  TransferOperation.zip => OperationType.compress,
  TransferOperation.unzip => OperationType.extract,
  TransferOperation.read || TransferOperation.write => null,
};

/// The connections of the job behind a progress of [operation]: the running
/// job of that kind, else the latest one that has started (a finished copy
/// keeps its route while its result is shown).
@visibleForTesting
({String source, String? target})? activeRouteIds(
  List<OperationJobSnapshot> jobs,
  TransferOperation operation,
) {
  final type = _jobTypeFor(operation);
  if (type == null) return null;
  final candidates = jobs.where(
    (job) => job.type == type && job.sourceProviderId != null,
  );
  final job =
      candidates
          .where((job) => job.state == OperationJobState.running)
          .firstOrNull ??
      candidates
          .where(
            (job) =>
                job.state != OperationJobState.queued &&
                job.state != OperationJobState.waitingForResources,
          )
          .lastOrNull;
  if (job == null) return null;
  return (source: job.sourceProviderId!, target: job.targetProviderId);
}

/// Resolves the route of the current [operation] into labels and the icons
/// the user picked (shared with the sidebar and the drive bars).
OperationRoute? watchOperationRoute(
  WidgetRef ref,
  BuildContext context,
  TransferOperation operation,
) {
  final jobs = ref.watch(operationJobsProvider).value ?? const [];
  final ids = activeRouteIds(jobs, operation);
  if (ids == null) return null;
  final connections = ref.watch(connectionRepositoryProvider);
  final itemIcons = ref.watch(settingsProvider).itemIcons;
  final scheme = Theme.of(context).colorScheme;
  final l10n = AppLocalizations.of(context)!;

  OperationRouteEnd? resolve(String? id) {
    if (id == null) return null;
    if (id == 'local') {
      final icon = resolveItemIcon(
        itemIcons,
        ItemIconKeys.local('/'),
        fallback: ItemIconDefaults.computer,
        fallbackColor: scheme.primary,
      );
      return OperationRouteEnd(
        label: l10n.navLocal,
        icon: icon.icon,
        color: icon.color,
      );
    }
    final profile = connections.where((p) => p.id == id).firstOrNull;
    if (profile == null) return null;
    final icon = resolveItemIcon(
      itemIcons,
      ItemIconKeys.connection(profile.id),
      fallback: ItemIconDefaults.connection(profile.type),
      fallbackColor: ItemIconDefaults.connectionColor(profile.type, scheme),
    );
    return OperationRouteEnd(
      label: profile.name,
      icon: icon.icon,
      color: icon.color,
    );
  }

  final source = resolve(ids.source);
  if (source == null) return null;
  return OperationRoute(source: source, target: resolve(ids.target));
}

enum PhaseStepState { done, active, pending }

/// Where [step] stands while the operation is in [current].
PhaseStepState phaseStepState(TransferPhase current, TransferPhase step) {
  if (step.index < current.index) return PhaseStepState.done;
  if (step == current) return PhaseStepState.active;
  return PhaseStepState.pending;
}

String phaseLabel(AppLocalizations l10n, TransferPhase phase) =>
    switch (phase) {
      TransferPhase.preparing => l10n.progressPhasePreparing,
      TransferPhase.transferring => l10n.progressPhaseTransferring,
      TransferPhase.finishing => l10n.progressPhaseFinishing,
      TransferPhase.verifying => l10n.progressPhaseVerifying,
    };

String formatProgressDuration(AppLocalizations l10n, Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  final seconds = duration.inSeconds.remainder(60);
  if (hours > 0) {
    return l10n.progressDurationHours('$hours', '$minutes');
  }
  if (minutes > 0) {
    return l10n.progressDurationMinutes('$minutes', '$seconds');
  }
  return l10n.progressDurationSeconds('$seconds');
}

/// How long is left, said honestly: an estimate only while bytes move at a
/// measured speed, "time unknown" while nothing measurable happens.
String progressTimeLabel(AppLocalizations l10n, TransferProgress progress) {
  if (progress.isPaused) return l10n.progressPaused;
  if (progress.state != TransferState.inProgress) return '';
  if (progress.currentPhase != TransferPhase.transferring ||
      progress.stage != null) {
    return l10n.progressTimeUnknown;
  }
  final eta = progress.estimatedRemaining;
  if (eta == null) return l10n.progressTimeCalculating;
  return l10n.progressTimeAbout(formatProgressDuration(l10n, eta));
}

String progressTitle(AppLocalizations l10n, TransferProgress progress) {
  switch (progress.state) {
    case TransferState.completed:
      return l10n.progressDone;
    case TransferState.failed:
      return l10n.progressFailed;
    case TransferState.cancelled:
      return l10n.progressCancelled;
    default:
      break;
  }
  if (progress.isPreparing) return l10n.progressScanning;
  return switch (progress.operation) {
    TransferOperation.copy => l10n.operationCopying(progress.totalFiles),
    TransferOperation.move => l10n.operationMoving(progress.totalFiles),
    TransferOperation.delete => l10n.operationDeleting(progress.totalFiles),
    TransferOperation.zip => l10n.progressZipping(
      '${progress.filesTransferred}',
      '${progress.totalFiles}',
    ),
    TransferOperation.unzip => l10n.progressUnzipping(
      '${progress.filesTransferred}',
    ),
    TransferOperation.sync => l10n.progressSyncing,
    TransferOperation.read => l10n.progressReading,
    TransferOperation.write => l10n.progressWriting,
  };
}

/// The line under the title: what is happening right now.
String progressDetailLine(AppLocalizations l10n, TransferProgress progress) {
  if (progress.isPreparing) {
    return l10n.progressScanned(
      '${progress.filesTransferred}',
      filesize(progress.overallBytesTransferred),
    );
  }
  if (progress.state == TransferState.failed && progress.error != null) {
    return progress.error!;
  }
  final verification = progress.verification;
  if (progress.state == TransferState.completed && verification != null) {
    final detail = verification.detail;
    if (detail != null && detail.isNotEmpty) return detail;
    return '${verification.displayLabel}  '
        '${l10n.progressFiles('${verification.verifiedFiles}', '${verification.expectedFiles}')}';
  }
  final file = progress.currentFile;
  var name = file?.name ?? '';
  if (name.isEmpty && file != null && file.path.isNotEmpty) {
    name =
        file.path
            .split(RegExp(r'[\\/]'))
            .where((segment) => segment.isNotEmpty)
            .lastOrNull ??
        '';
  }
  return progressFileLine(progress, fileName: name, fallback: '');
}

bool _isArchive(TransferOperation operation) =>
    operation == TransferOperation.zip || operation == TransferOperation.unzip;

bool _hasPhases(TransferOperation operation) =>
    operation == TransferOperation.copy ||
    operation == TransferOperation.move ||
    operation == TransferOperation.sync;

/// The colour of the operation: turquoise, resin for archive work and while
/// paused, then the outcome once it ends.
Color progressAccent(ThemeData theme, TransferProgress progress) {
  final fir = FirColors.of(theme);
  return switch (progress.state) {
    TransferState.completed => fir.success,
    TransferState.failed => theme.colorScheme.error,
    TransferState.cancelled => theme.colorScheme.onSurfaceVariant,
    _ when progress.isPaused || _isArchive(progress.operation) => fir.archive,
    _ => theme.colorScheme.primary,
  };
}

/// The fraction drawn on the route: the whole batch, else the file count.
double? progressRouteValue(TransferProgress progress) {
  if (progress.state == TransferState.completed) return 1;
  if (progress.isPreparing) return null;
  // A delete frees bytes only with its files; the folders after them weigh
  // nothing, so a byte share would sit at 100% while they are deleted.
  if (progress.operation == TransferOperation.delete) {
    return progress.fileFraction ?? progress.overallFraction;
  }
  return progress.overallFraction ?? progress.fileFraction;
}

IconData operationIcon(TransferOperation operation) => switch (operation) {
  TransferOperation.copy => Icons.copy_rounded,
  TransferOperation.move => Icons.drive_file_move_rounded,
  TransferOperation.delete => Icons.delete_outline_rounded,
  TransferOperation.zip => Icons.folder_zip_outlined,
  TransferOperation.unzip => Icons.unarchive_outlined,
  TransferOperation.sync => Icons.sync_rounded,
  TransferOperation.read => Icons.download_rounded,
  TransferOperation.write => Icons.upload_rounded,
};

/// The progress panel above the function bar. Its one bold element is the
/// route: the line from the source drive to the target drive is the
/// progress bar, so where the files go and how far they got read as one.
class OperationProgressPanel extends StatelessWidget {
  const OperationProgressPanel({
    super.key,
    required this.progress,
    required this.onTogglePause,
    required this.onMinimize,
    required this.onCancel,
    this.route,
    this.onRetryAsAdmin,
    this.onExplain,
    this.onDismiss,
  });

  final TransferProgress progress;
  final OperationRoute? route;
  final VoidCallback onTogglePause;
  final VoidCallback onMinimize;
  final VoidCallback onCancel;
  final VoidCallback? onRetryAsAdmin;

  /// Asks the assistant about a failure; null hides the button.
  final VoidCallback? onExplain;

  /// Closes a finished panel that does not close by itself.
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fir = FirColors.of(theme);
    final l10n = AppLocalizations.of(context)!;
    final accent = progressAccent(theme, progress);
    final value = progressRouteValue(progress);
    final running = progress.state == TransferState.inProgress;
    final muted = theme.colorScheme.onSurfaceVariant;
    const tabular = [FontFeature.tabularFigures()];
    final detail = progressDetailLine(l10n, progress);
    final time = progressTimeLabel(l10n, progress);
    final showSpeed =
        running &&
        !progress.isPaused &&
        progress.stage == null &&
        progress.currentPhase == TransferPhase.transferring &&
        progress.speed > 0;

    return Container(
      margin: const EdgeInsets.fromLTRB(24, 0, 24, 12),
      padding: const EdgeInsets.fromLTRB(20, 14, 10, 14),
      decoration: BoxDecoration(
        color: fir.floatingSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: fir.hairline),
        boxShadow: [
          BoxShadow(
            color: fir.shadow,
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _RouteLane(
                  route: route,
                  operation: progress.operation,
                  value: value,
                  accent: accent,
                  track: fir.progressTrack,
                  waiting:
                      running &&
                      !progress.isPaused &&
                      (value == null ||
                          progress.currentPhase == TransferPhase.finishing ||
                          progress.currentPhase == TransferPhase.verifying),
                ),
              ),
              const SizedBox(width: 18),
              ConstrainedBox(
                // Room for "%99" so the route does not shift as digits
                // change; "%100" may take a little more.
                constraints: const BoxConstraints(minWidth: 64),
                child: Text(
                  value == null
                      ? ''
                      : l10n.progressPercent('${(value * 100).round()}'),
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  softWrap: false,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w600,
                    fontFeatures: tabular,
                    height: 1,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (running) ...[
                IconButton(
                  tooltip: progress.isPaused
                      ? l10n.progressResume
                      : l10n.progressPause,
                  onPressed: onTogglePause,
                  icon: Icon(
                    progress.isPaused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                  ),
                ),
                IconButton(
                  tooltip: l10n.progressMinimize,
                  onPressed: onMinimize,
                  icon: const Icon(Icons.picture_in_picture_alt_rounded),
                ),
                IconButton(
                  tooltip: l10n.actionCancel,
                  onPressed: onCancel,
                  icon: const Icon(Icons.close_rounded),
                ),
              ] else ...[
                if (onExplain != null && progress.state == TransferState.failed)
                  TextButton.icon(
                    key: const ValueKey('progress-explain'),
                    onPressed: onExplain,
                    icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                    label: Text(l10n.assistantAsk),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Icon(switch (progress.state) {
                    TransferState.completed => Icons.check_circle_rounded,
                    TransferState.failed => Icons.error_rounded,
                    _ => Icons.cancel_rounded,
                  }, color: accent),
                ),
                if (onDismiss != null)
                  IconButton(
                    key: const ValueKey('progress-dismiss'),
                    tooltip: l10n.actionClose,
                    onPressed: onDismiss,
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  progressTitle(l10n, progress),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: _isArchive(progress.operation) && running
                        ? accent
                        : null,
                  ),
                ),
                if (progress.totalFiles > 1 && !progress.isPreparing) ...[
                  const SizedBox(width: 10),
                  Text(
                    l10n.progressFiles(
                      '${progress.filesTransferred}',
                      '${progress.totalFiles}',
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: muted,
                      fontFeatures: tabular,
                    ),
                  ),
                ],
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    detail,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: progress.state == TransferState.failed
                          ? theme.colorScheme.error
                          : muted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // The current file's bar keeps its place for the whole batch: it
          // used to come and go between files, and every change of the
          // panel's height made the file lists above it jump.
          if (running && progress.totalFiles > 1) ...[
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: LinearProgressIndicator(
                  // Full once the file's bytes are sent (the server or the
                  // check takes over), empty before its size is known.
                  value: switch (progress.currentPhase) {
                    TransferPhase.finishing || TransferPhase.verifying => 1,
                    _ => progress.currentFileFraction ?? 0,
                  },
                  minHeight: 3,
                  color: fir.fileProgress,
                  backgroundColor: fir.progressTrack,
                ),
              ),
            ),
          ],
          if (running || _hasPhases(progress.operation)) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Row(
                children: [
                  if (_hasPhases(progress.operation))
                    _PhaseTrack(
                      current: progress.state == TransferState.completed
                          ? null
                          : progress.currentPhase,
                      accent: accent,
                      labelOf: (phase) => phaseLabel(l10n, phase),
                    ),
                  const Spacer(),
                  if (!progress.isPreparing &&
                      progress.overallTotalBytes > 0) ...[
                    Text(
                      '${filesize(progress.overallBytesTransferred)} / '
                      '${filesize(progress.overallTotalBytes)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: muted,
                        fontFeatures: tabular,
                      ),
                    ),
                    const SizedBox(width: 14),
                  ],
                  if (showSpeed) ...[
                    Text(
                      l10n.progressSpeed(filesize(progress.speed.round())),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: muted,
                        fontFeatures: tabular,
                      ),
                    ),
                    const SizedBox(width: 14),
                  ],
                  if (time.isNotEmpty)
                    Text(
                      time,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: progress.isPaused ? accent : muted,
                        fontWeight: FontWeight.w600,
                        fontFeatures: tabular,
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (progress.state == TransferState.failed &&
              progress.permissionRecovery != null) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      l10n.progressInaccessible(
                        progress.permissionRecovery!.inaccessiblePaths.join(
                          ', ',
                        ),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  FilledButton.icon(
                    onPressed: onRetryAsAdmin,
                    icon: const Icon(Icons.admin_panel_settings_outlined),
                    label: Text(l10n.progressRetryAsAdmin),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Source drive, the line between them that fills as the work goes, target
/// drive. Without a known route the line starts at the operation's icon.
class _RouteLane extends StatelessWidget {
  const _RouteLane({
    required this.route,
    required this.operation,
    required this.value,
    required this.accent,
    required this.track,
    required this.waiting,
  });

  final OperationRoute? route;
  final TransferOperation operation;
  final double? value;
  final Color accent;
  final Color track;
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    final source = route?.source;
    final target = route?.target;
    return Row(
      children: [
        if (source != null)
          _RouteEnd(end: source)
        else
          Icon(operationIcon(operation), size: 20, color: accent),
        const SizedBox(width: 12),
        Expanded(
          child: OperationRouteLine(
            value: value,
            accent: accent,
            track: track,
            waiting: waiting,
            hasTarget: target != null,
          ),
        ),
        if (target != null) ...[
          const SizedBox(width: 12),
          _RouteEnd(end: target),
        ],
      ],
    );
  }
}

class _RouteEnd extends StatelessWidget {
  const _RouteEnd({required this.end});

  final OperationRouteEnd end;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final icon = Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: end.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(end.icon, size: 18, color: end.color),
    );
    final label = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 150),
      child: Text(
        end.label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [icon, const SizedBox(width: 8), label],
    );
  }
}

/// The route itself: solid and thick where the work is done, a dotted thin
/// track where it is still to go, a bead at the current point. While the
/// server finishes or the engine verifies, the bead breathes at the target
/// end instead of pretending to move.
class OperationRouteLine extends StatefulWidget {
  const OperationRouteLine({
    super.key,
    required this.value,
    required this.accent,
    required this.track,
    required this.waiting,
    required this.hasTarget,
  });

  final double? value;
  final Color accent;
  final Color track;
  final bool waiting;
  final bool hasTarget;

  @override
  State<OperationRouteLine> createState() => _OperationRouteLineState();
}

class _OperationRouteLineState extends State<OperationRouteLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(OperationRouteLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final animate =
        widget.waiting &&
        !(MediaQuery.maybeDisableAnimationsOf(context) ?? false);
    if (animate && !_pulse.isAnimating) {
      unawaited(_pulse.repeat());
    } else if (!animate && _pulse.isAnimating) {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      value: widget.value == null ? null : '${(widget.value! * 100).round()}%',
      child: SizedBox(
        height: 18,
        child: AnimatedBuilder(
          animation: _pulse,
          builder: (context, _) => CustomPaint(
            painter: _RoutePainter(
              value: widget.value,
              accent: widget.accent,
              core: FirColors.of(Theme.of(context)).floatingSurface,
              track: widget.track,
              pulse: _pulse.value,
              hasTarget: widget.hasTarget,
            ),
          ),
        ),
      ),
    );
  }
}

class _RoutePainter extends CustomPainter {
  _RoutePainter({
    required this.value,
    required this.accent,
    required this.core,
    required this.track,
    required this.pulse,
    required this.hasTarget,
  });

  final double? value;
  final Color accent;
  final Color core;
  final Color track;
  final double pulse;
  final bool hasTarget;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final fraction = value ?? 0;
    final doneX = size.width * fraction;

    final dots = Paint()
      ..color = track
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3;
    const gap = 7.0;
    for (var x = doneX + gap; x < size.width; x += gap) {
      canvas.drawLine(Offset(x, y), Offset(x + 0.01, y), dots);
    }

    if (doneX > 0) {
      canvas.drawLine(
        Offset(0, y),
        Offset(doneX, y),
        Paint()
          ..color = accent
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 4,
      );
    }

    if (hasTarget) {
      canvas.drawCircle(
        Offset(size.width - 2, y),
        3,
        Paint()..color = fraction >= 1 ? accent : track,
      );
    }

    final bead = Offset(value == null ? 0 : doneX.clamp(5, size.width - 5), y);
    if (pulse > 0) {
      final ring = math.sin(pulse * math.pi);
      canvas.drawCircle(
        bead,
        6 + 5 * pulse,
        Paint()..color = accent.withValues(alpha: 0.28 * ring),
      );
    }
    canvas.drawCircle(bead, 6, Paint()..color = accent);
    canvas.drawCircle(bead, 2.5, Paint()..color = core);
  }

  @override
  bool shouldRepaint(_RoutePainter old) =>
      old.value != value ||
      old.accent != accent ||
      old.core != core ||
      old.track != track ||
      old.pulse != pulse ||
      old.hasTarget != hasTarget;
}

/// Preparing, transfer, finishing, verifying: done steps filled, the
/// current one ringed and named in full colour, later ones faint.
class _PhaseTrack extends StatelessWidget {
  const _PhaseTrack({
    required this.current,
    required this.accent,
    required this.labelOf,
  });

  /// Null once everything is done.
  final TransferPhase? current;
  final Color accent;
  final String Function(TransferPhase) labelOf;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fir = FirColors.of(theme);
    final children = <Widget>[];
    for (final phase in TransferPhase.values) {
      final state = current == null
          ? PhaseStepState.done
          : phaseStepState(current!, phase);
      if (children.isNotEmpty) {
        children.add(
          Container(
            width: 16,
            height: 1.5,
            margin: const EdgeInsets.symmetric(horizontal: 6),
            color: state == PhaseStepState.pending ? fir.hairline : accent,
          ),
        );
      }
      children.add(
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: state == PhaseStepState.done ? accent : null,
                border: Border.all(
                  color: state == PhaseStepState.pending
                      ? fir.hairline
                      : accent,
                  width: state == PhaseStepState.active ? 2.5 : 1.5,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              labelOf(phase),
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: state == PhaseStepState.active
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: switch (state) {
                  PhaseStepState.active => theme.colorScheme.onSurface,
                  PhaseStepState.done => theme.colorScheme.onSurfaceVariant,
                  PhaseStepState.pending =>
                    theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
                },
              ),
            ),
          ],
        ),
      );
    }
    return Row(mainAxisSize: MainAxisSize.min, children: children);
  }
}
