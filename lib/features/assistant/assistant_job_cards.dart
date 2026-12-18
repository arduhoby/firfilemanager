import 'dart:async';

import 'package:filesize/filesize.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/fir_colors.dart';
import '../../l10n/generated/app_localizations.dart' as gen;
import '../file_operations/sync_job_models.dart';
import 'assistant_controller.dart';
import 'assistant_error_report.dart';

/// "Her gün 02:00", "Her Pzt, Cum 21:30", "Bir kez, 14 Mar 2027 09:05".
String scheduleText(
  gen.AppLocalizations l10n,
  SyncSchedule schedule,
  String locale,
) {
  String two(int value) => value.toString().padLeft(2, '0');
  final time = '${two(schedule.hour)}:${two(schedule.minute)}';
  return switch (schedule.type) {
    SyncScheduleType.manual => l10n.assistantScheduleManual,
    SyncScheduleType.daily => l10n.assistantScheduleDaily(time),
    SyncScheduleType.weekly => l10n.assistantScheduleWeekly(
      [
        for (final day in schedule.weekdays.toList()..sort())
          // 2024-01-01 was a Monday.
          DateFormat.E(locale).format(DateTime(2024, 1, day)),
      ].join(', '),
      time,
    ),
    SyncScheduleType.once => l10n.assistantScheduleOnce(
      schedule.onceAt == null ? time : dateTimeText(schedule.onceAt!, locale),
    ),
  };
}

String dateTimeText(DateTime value, String locale) =>
    DateFormat.yMMMd(locale).add_Hm().format(value);

String outcomeText(gen.AppLocalizations l10n, SyncRunOutcome outcome) =>
    switch (outcome) {
      SyncRunOutcome.success => l10n.assistantOutcomeSuccess,
      SyncRunOutcome.partialFailure => l10n.assistantOutcomePartial,
      SyncRunOutcome.failed => l10n.assistantOutcomeFailed,
      SyncRunOutcome.cancelled => l10n.assistantOutcomeCancelled,
    };

String _duration(Duration value) {
  if (value.inHours > 0) {
    return '${value.inHours} sa ${value.inMinutes.remainder(60)} dk';
  }
  if (value.inMinutes > 0) {
    return '${value.inMinutes} dk ${value.inSeconds.remainder(60)} sn';
  }
  return '${value.inSeconds} sn';
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.children,
    this.color,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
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
                Icon(icon, size: 18, color: color ?? scheme.primary),
                const SizedBox(width: 8),
                Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
              ],
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// The saved jobs with their schedules and last results.
class AssistantJobListCard extends StatelessWidget {
  const AssistantJobListCard({super.key, required this.jobs});

  final List<SyncJob> jobs;

  @override
  Widget build(BuildContext context) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return _InfoCard(
      icon: Icons.event_repeat_outlined,
      title: l10n.assistantJobsTitle,
      children: [
        if (jobs.isEmpty) Text(l10n.assistantJobsEmpty, style: muted),
        for (final job in jobs)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(job.name, style: theme.textTheme.bodyMedium),
                Text(
                  '${job.source.path} → ${job.destination.path}',
                  style: muted,
                ),
                Text(scheduleText(l10n, job.schedule, locale), style: muted),
                if (job.nextRunAt case final next?)
                  Text(
                    l10n.assistantJobNext(dateTimeText(next, locale)),
                    style: muted,
                  ),
                if ((job.lastRunAt, job.lastOutcome) case (
                  final last?,
                  final outcome?,
                ))
                  Text(
                    l10n.assistantJobLast(
                      dateTimeText(last, locale),
                      outcomeText(l10n, outcome),
                    ),
                    style: muted,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// What a run did: the outcome, the counts, the time it took and the
/// files that failed, with a way to ask the assistant about them.
class AssistantReportCard extends ConsumerWidget {
  const AssistantReportCard({super.key, required this.report, this.jobName});

  final SyncRunReport? report;
  final String? jobName;

  static const _shownFailures = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context).toLanguageTag();
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final report = this.report;
    if (report == null) {
      return _InfoCard(
        icon: Icons.summarize_outlined,
        title: l10n.assistantReportTitle(jobName ?? ''),
        children: [
          Text(
            jobName == null
                ? l10n.assistantReportNoneAny
                : l10n.assistantReportNone,
            style: muted,
          ),
        ],
      );
    }
    final ok = report.outcome == SyncRunOutcome.success;
    final color = ok
        ? FirColors.of(theme).success
        : report.outcome == SyncRunOutcome.cancelled
        ? scheme.onSurfaceVariant
        : scheme.error;
    final failures = report.failures;
    return _InfoCard(
      icon: ok ? Icons.task_alt : Icons.report_outlined,
      color: color,
      title: l10n.assistantReportTitle(report.jobName),
      children: [
        Text(
          '${dateTimeText(report.completedAt, locale)}, '
          '${outcomeText(l10n, report.outcome)}',
          style: theme.textTheme.bodySmall?.copyWith(color: color),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.assistantReportCounts(
            '${report.scannedFiles}',
            '${report.createdFiles}',
            '${report.updatedFiles}',
            '${report.failedFiles}',
          ),
          style: muted,
        ),
        Text(
          l10n.assistantReportTransfer(
            filesize(report.transferredBytes),
            _duration(report.completedAt.difference(report.startedAt)),
          ),
          style: muted,
        ),
        if (failures.isNotEmpty) ...[
          const SizedBox(height: 6),
          for (final failure in failures.take(_shownFailures))
            Text(
              '${failure.relativePath}: ${redactSecrets(failure.message)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.error),
            ),
          if (failures.length > _shownFailures)
            Text(
              l10n.assistantReportMoreFailures(
                '${failures.length - _shownFailures}',
              ),
              style: muted,
            ),
        ],
        if (!ok && report.outcome != SyncRunOutcome.cancelled)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const ValueKey('report-explain'),
              onPressed: () => unawaited(
                ref
                    .read(assistantControllerProvider.notifier)
                    .explain(
                      AssistantErrorReport(
                        message: [
                          outcomeText(l10n, report.outcome),
                          for (final failure in failures.take(_shownFailures))
                            '${failure.relativePath}: ${failure.message}',
                        ].join('\n'),
                        operation: 'sync',
                      ),
                    ),
              ),
              icon: const Icon(Icons.auto_awesome_outlined, size: 18),
              label: Text(l10n.assistantAsk),
            ),
          ),
      ],
    );
  }
}
