import 'package:flutter/material.dart';

import '../../../core/storage/models/transfer_progress.dart';
import '../../../core/theme/fir_colors.dart';
import '../../../l10n/generated/app_localizations.dart';
import 'operation_progress_panel.dart';

/// The progress panel folded into the bottom-right corner while the user
/// works on: the same route line, the current phase and the honest time.
class FloatingOperationMiniBox extends StatelessWidget {
  const FloatingOperationMiniBox({
    super.key,
    required this.progress,
    required this.onRestore,
    required this.onTogglePause,
    required this.onCancel,
    this.route,
  });

  final TransferProgress progress;
  final OperationRoute? route;
  final VoidCallback onRestore;
  final VoidCallback onTogglePause;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fir = FirColors.of(theme);
    final l10n = AppLocalizations.of(context)!;
    final accent = progressAccent(theme, progress);
    final value = progressRouteValue(progress);
    final running = progress.state == TransferState.inProgress;
    final stage = progress.stage;
    final status = progress.isPaused
        ? l10n.progressPaused
        : stage != null && stage.isNotEmpty
        ? stage
        : running
        ? phaseLabel(l10n, progress.currentPhase)
        : progressTitle(l10n, progress);
    final time = progress.isPaused ? '' : progressTimeLabel(l10n, progress);
    final source = route?.source;
    final target = route?.target;

    Widget end(IconData icon, Color color) => Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Icon(icon, size: 15, color: color),
    );

    return Positioned(
      bottom: 24,
      right: 24,
      child: Material(
        color: fir.floatingSurface,
        elevation: 0,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: 340,
          padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: fir.hairline),
            boxShadow: [
              BoxShadow(
                color: fir.shadow,
                blurRadius: 22,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        if (source != null)
                          Tooltip(
                            message: source.label,
                            child: end(source.icon, source.color),
                          )
                        else
                          Icon(
                            operationIcon(progress.operation),
                            size: 18,
                            color: accent,
                          ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OperationRouteLine(
                            value: value,
                            accent: accent,
                            track: fir.progressTrack,
                            hasTarget: target != null,
                            waiting:
                                running &&
                                !progress.isPaused &&
                                (value == null ||
                                    progress.currentPhase ==
                                        TransferPhase.finishing ||
                                    progress.currentPhase ==
                                        TransferPhase.verifying),
                          ),
                        ),
                        if (target != null) ...[
                          const SizedBox(width: 8),
                          Tooltip(
                            message: target.label,
                            child: end(target.icon, target.color),
                          ),
                        ],
                        const SizedBox(width: 10),
                        Text(
                          value == null
                              ? ''
                              : l10n.progressPercent(
                                  '${(value * 100).round()}',
                                ),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.w600,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            status,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: progress.isPaused
                                  ? accent
                                  : theme.colorScheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (time.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          Text(
                            time,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              if (running)
                IconButton(
                  tooltip: progress.isPaused
                      ? l10n.progressResume
                      : l10n.progressPause,
                  visualDensity: VisualDensity.compact,
                  onPressed: onTogglePause,
                  icon: Icon(
                    progress.isPaused
                        ? Icons.play_arrow_rounded
                        : Icons.pause_rounded,
                    size: 20,
                  ),
                ),
              IconButton(
                tooltip: l10n.progressRestore,
                visualDensity: VisualDensity.compact,
                onPressed: onRestore,
                icon: const Icon(Icons.open_in_full_rounded, size: 18),
              ),
              if (running)
                IconButton(
                  tooltip: l10n.actionCancel,
                  visualDensity: VisualDensity.compact,
                  onPressed: onCancel,
                  icon: const Icon(Icons.close_rounded, size: 18),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
