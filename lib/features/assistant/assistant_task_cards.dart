import 'dart:async';

import 'package:filesize/filesize.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/storage/storage_provider.dart';
import '../../l10n/generated/app_localizations.dart' as gen;
import 'assistant_controller.dart';
import 'assistant_file_search.dart';
import 'assistant_planner.dart';

String fileKindLabel(gen.AppLocalizations l10n, FileKind kind) =>
    switch (kind) {
      FileKind.image => l10n.assistantKindImage,
      FileKind.video => l10n.assistantKindVideo,
      FileKind.audio => l10n.assistantKindAudio,
      FileKind.document => l10n.assistantKindDocument,
      FileKind.archive => l10n.assistantKindArchive,
      FileKind.other => l10n.assistantKindOther,
    };

/// A search or a disk analysis: its progress while it runs, then what it
/// found. Clicking a file opens its folder in the active panel.
class AssistantTaskCard extends ConsumerWidget {
  const AssistantTaskCard({super.key, required this.item});

  final AssistantTaskItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final task = item.task;
    final isSearch = task is FileSearchTask;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outlineVariant, width: 0.8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isSearch ? Icons.search : Icons.pie_chart_outline,
                  size: 18,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isSearch
                        ? l10n.assistantSearchTitle
                        : l10n.assistantAnalysisTitle,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              task.root,
              style: muted,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            ...switch (item.status) {
              TaskStatus.running => _running(context, ref, l10n, muted),
              TaskStatus.failed => [
                Text(
                  l10n.assistantTaskFailed(item.error ?? ''),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ],
              TaskStatus.done || TaskStatus.cancelled => [
                if (item.search case final result?)
                  ..._searchResult(context, ref, l10n, result),
                if (item.analysis case final analysis?)
                  ..._analysis(context, ref, l10n, analysis),
              ],
            },
          ],
        ),
      ),
    );
  }

  List<Widget> _running(
    BuildContext context,
    WidgetRef ref,
    gen.AppLocalizations l10n,
    TextStyle? muted,
  ) => [
    Row(
      children: [
        const SizedBox.square(
          dimension: 14,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            l10n.assistantTaskScanned('${item.progress?.files ?? 0}'),
            style: muted,
          ),
        ),
        TextButton(
          key: const ValueKey('assistant-task-stop'),
          onPressed: () =>
              ref.read(assistantControllerProvider.notifier).stopTask(item.id),
          child: Text(l10n.assistantTaskStop),
        ),
      ],
    ),
    if (item.progress?.currentPath case final path?)
      Text(path, style: muted, maxLines: 1, overflow: TextOverflow.ellipsis),
  ];

  List<Widget> _gaps(
    gen.AppLocalizations l10n,
    ScanGaps gaps,
    TextStyle? style,
  ) => [
    if (gaps.cancelled) Text(l10n.assistantGapStopped, style: style),
    if (gaps.limitReached) Text(l10n.assistantGapLimit, style: style),
    if (gaps.unreadable > 0)
      Text(l10n.assistantGapUnreadable('${gaps.unreadable}'), style: style),
  ];

  List<Widget> _searchResult(
    BuildContext context,
    WidgetRef ref,
    gen.AppLocalizations l10n,
    FileSearchResult result,
  ) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return [
      Text(
        result.total == 0
            ? l10n.assistantSearchNone
            : l10n.assistantSearchFound('${result.total}'),
        style: theme.textTheme.bodyMedium,
      ),
      Text(l10n.assistantTaskScanned('${result.scanned}'), style: muted),
      ..._gaps(l10n, result.gaps, muted),
      if (result.total > result.files.length)
        Text(
          l10n.assistantSearchShowing('${result.files.length}'),
          style: muted,
        ),
      if (result.files.isNotEmpty) ...[
        const SizedBox(height: 6),
        for (final file in result.files) _FileRow(task: item.task, file: file),
        Text(l10n.assistantRevealHint, style: muted),
      ],
    ];
  }

  List<Widget> _analysis(
    BuildContext context,
    WidgetRef ref,
    gen.AppLocalizations l10n,
    DiskAnalysis analysis,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final heading = theme.textTheme.labelMedium;
    final kinds = analysis.byKind.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      Text(
        l10n.assistantAnalysisTotal(
          filesize(analysis.bytes),
          '${analysis.files}',
        ),
        style: theme.textTheme.bodyMedium,
      ),
      if (analysis.space case final DiskSpaceInfo space)
        Text(
          l10n.assistantAnalysisDisk(
            filesize(space.freeBytes),
            filesize(space.totalBytes),
          ),
          style: muted,
        ),
      ..._gaps(l10n, analysis.gaps, muted),
      if (analysis.children.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(l10n.assistantAnalysisBiggest, style: heading),
        const SizedBox(height: 4),
        for (final child in analysis.children)
          _ShareBar(task: item.task, share: child, total: analysis.bytes),
      ],
      if (kinds.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(l10n.assistantAnalysisKinds, style: heading),
        Text(
          [
            for (final MapEntry(:key, :value) in kinds)
              if (value > 0) '${fileKindLabel(l10n, key)} ${filesize(value)}',
          ].join(', '),
          style: muted,
        ),
      ],
      if (analysis.hiddenBytes > 0)
        Text(
          l10n.assistantAnalysisHidden(filesize(analysis.hiddenBytes)),
          style: muted,
        ),
      if (analysis.largest.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(l10n.assistantAnalysisLargestFiles, style: heading),
        for (final file in analysis.largest)
          _FileRow(task: item.task, file: file),
      ],
    ];
  }
}

class _FileRow extends ConsumerWidget {
  const _FileRow({required this.task, required this.file});

  final AssistantTask task;
  final FoundFile file;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () => unawaited(
        ref.read(assistantRevealProvider)(task.provider, file.folder),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              file.name,
              style: theme.textTheme.bodySmall,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              [
                filesize(file.size),
                if (file.modified case final modified?)
                  DateFormat.yMMMd(locale).format(modified),
                file.folder,
              ].join(', '),
              style: muted,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// One item of the analysed folder with a bar for its share of the whole.
class _ShareBar extends ConsumerWidget {
  const _ShareBar({
    required this.task,
    required this.share,
    required this.total,
  });

  final AssistantTask task;
  final FolderShare share;
  final int total;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fraction = total == 0 ? 0.0 : share.bytes / total;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: share.isFolder
          ? () => unawaited(
              ref.read(assistantRevealProvider)(task.provider, share.path),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  share.isFolder
                      ? Icons.folder_outlined
                      : Icons.insert_drive_file_outlined,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    share.name,
                    style: theme.textTheme.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${filesize(share.bytes)}  ${(fraction * 100).round()}%',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: fraction.clamp(0, 1),
                minHeight: 4,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
