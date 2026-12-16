import 'package:filesize/filesize.dart';
import 'package:flutter/material.dart';

import '../../../core/storage/models/transfer_progress.dart';
import '../../../core/theme/fir_colors.dart';
import 'progress_stage_text.dart';

/// A floating compact indicator displayed in the bottom-right corner when
/// an active file operation is minimized to background.
class FloatingOperationMiniBox extends StatelessWidget {
  const FloatingOperationMiniBox({
    super.key,
    required this.progress,
    required this.onRestore,
    required this.onTogglePause,
    required this.onCancel,
  });

  final TransferProgress progress;
  final VoidCallback onRestore;
  final VoidCallback onTogglePause;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fir = FirColors.of(theme);

    final overallValue = progress.isPreparing
        ? null
        : progress.overallFraction ?? progress.fileFraction;
    final overallPercent = overallValue == null
        ? null
        : (overallValue * 100).round();

    final isPaused = progress.isPaused;
    // Paused and archive work both use resin: something that is not a plain
    // transfer, shown apart from the fir-green accent.
    final accentColor = isPaused ||
            progress.operation == TransferOperation.zip ||
            progress.operation == TransferOperation.unzip
        ? fir.archive
        : theme.colorScheme.primary;

    return Positioned(
      bottom: 24,
      right: 24,
      child: Material(
        color: Colors.transparent,
        elevation: 12,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 320,
          decoration: BoxDecoration(
            color: fir.floatingSurface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.4),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: fir.shadow,
                blurRadius: 18,
                spreadRadius: 2,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              child: Row(
                children: [
                    // Circular progress with icon/percent in center
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 36,
                          height: 36,
                          child: CircularProgressIndicator(
                            value: isPaused ? overallValue : overallValue,
                            strokeWidth: 3,
                            color: accentColor,
                            backgroundColor: accentColor.withValues(alpha: 0.15),
                          ),
                        ),
                        if (isPaused)
                          Icon(
                            Icons.pause,
                            size: 16,
                            color: accentColor,
                          )
                        else if (overallPercent != null)
                          Text(
                            '$overallPercent%',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontWeight: FontWeight.bold,
                              fontSize: 10,
                              color: accentColor,
                            ),
                          )
                        else
                          Icon(
                            _operationIcon(progress.operation),
                            size: 16,
                            color: accentColor,
                          ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    // Title and subtitle
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  isPaused
                                      ? 'Duraklatıldı'
                                      : _operationLabel(progress.operation),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.bold,
                                    color: isPaused ? accentColor : null,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isPaused) ...[
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accentColor.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'PAUSED',
                                    style: TextStyle(
                                      fontSize: 8,
                                      fontWeight: FontWeight.bold,
                                      color: accentColor,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            progressFileLine(
                              progress,
                              fileName: progress.currentFile?.name ?? '',
                              fallback: progress.isPreparing
                                  ? 'Hazırlanıyor...'
                                  : 'İşleniyor...',
                            ),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (progress.speed > 0 &&
                              !isPaused &&
                              progress.stage == null) ...[
                            const SizedBox(height: 1),
                            Text(
                              '${filesize(progress.speed.round())}/s',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    // Actions: Restore, Pause/Resume, Cancel
                    IconButton(
                      icon: Icon(
                        isPaused ? Icons.play_arrow : Icons.pause,
                        size: 20,
                        color: isPaused
                            ? fir.success
                            : theme.colorScheme.onSurfaceVariant,
                      ),
                      tooltip: isPaused ? 'Devam Et' : 'Durdur (Geçici)',
                      visualDensity: VisualDensity.compact,
                      onPressed: onTogglePause,
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.open_in_full,
                        size: 18,
                      ),
                      tooltip: 'Ön Plana Al',
                      visualDensity: VisualDensity.compact,
                      onPressed: onRestore,
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.close,
                        size: 18,
                      ),
                      tooltip: 'İptal Et',
                      visualDensity: VisualDensity.compact,
                      onPressed: onCancel,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

  IconData _operationIcon(TransferOperation op) => switch (op) {
        TransferOperation.copy => Icons.copy,
        TransferOperation.move => Icons.drive_file_move,
        TransferOperation.delete => Icons.delete_outline,
        TransferOperation.zip => Icons.folder_zip_outlined,
        TransferOperation.unzip => Icons.unarchive_outlined,
        TransferOperation.sync => Icons.sync,
        TransferOperation.read => Icons.download,
        TransferOperation.write => Icons.upload,
      };

  String _operationLabel(TransferOperation op) => switch (op) {
        TransferOperation.copy => 'Kopyalanıyor',
        TransferOperation.move => 'Taşınıyor',
        TransferOperation.delete => 'Siliniyor',
        TransferOperation.zip => 'Sıkıştırılıyor',
        TransferOperation.unzip => 'Arşivden Çıkarılıyor',
        TransferOperation.sync => 'Senkronize Ediliyor',
        TransferOperation.read => 'Okunuyor',
        TransferOperation.write => 'Yazılıyor',
      };
}
