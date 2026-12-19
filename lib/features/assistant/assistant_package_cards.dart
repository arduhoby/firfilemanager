import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/mole.dart';
import '../../core/platform/package_manager.dart';
import '../../l10n/generated/app_localizations.dart' as gen;
import 'assistant_controller.dart';

String packageKindLabel(gen.AppLocalizations l10n, PackageKind kind) =>
    switch (kind) {
      PackageKind.app => l10n.assistantPackageApp,
      PackageKind.tool => l10n.assistantPackageTool,
    };

/// Programs a search found; each one not yet installed can be offered for
/// installing, which shows the usual approval card.
class AssistantPackageListCard extends ConsumerWidget {
  const AssistantPackageListCard({super.key, required this.item});

  final AssistantPackageListItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final info = item.info;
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
                Icon(Icons.apps_outlined, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.assistantPackagesTitle(info.query),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (info.packages.isEmpty)
              Text(l10n.assistantPackagesEmpty, style: muted),
            for (final package in info.packages)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(package.name, style: theme.textTheme.bodyMedium),
                          Text(
                            [
                              package.id,
                              packageKindLabel(l10n, package.kind),
                              ?package.version,
                            ].join(', '),
                            style: muted,
                          ),
                          if (package.description case final about?)
                            Text(about, style: muted),
                        ],
                      ),
                    ),
                    if (package.installed)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          l10n.assistantPackageInstalled,
                          style: muted,
                        ),
                      )
                    else
                      TextButton(
                        key: ValueKey('package-install-${package.id}'),
                        onPressed: () => ref
                            .read(assistantControllerProvider.notifier)
                            .proposeInstall(
                              info.manager,
                              package,
                              from: item.id,
                            ),
                        child: Text(l10n.assistantPackageInstall),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The installer's last lines while it runs.
class InstallOutput extends StatelessWidget {
  const InstallOutput({super.key, required this.lines});

  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        lines.join('\n'),
        style: theme.textTheme.bodySmall?.copyWith(
          fontFamily: 'Menlo',
          fontFamilyFallback: const ['Consolas', 'monospace'],
          fontSize: 11,
        ),
      ),
    );
  }
}

/// Mole's cleanup preview: its latest line while it looks, then what it
/// found by section. The cleanup itself is a separate approval card.
class AssistantCleanScanCard extends ConsumerWidget {
  const AssistantCleanScanCard({super.key, required this.item});

  final AssistantCleanScanItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final preview = item.preview;
    final sections = <String, List<CleanItem>>{};
    for (final found in preview?.items ?? const <CleanItem>[]) {
      sections.putIfAbsent(found.section, () => []).add(found);
    }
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
                  Icons.cleaning_services_outlined,
                  size: 18,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l10n.assistantCleanScanTitle,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...switch (item.status) {
              TaskStatus.running => [
                Row(
                  children: [
                    const SizedBox.square(
                      dimension: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(l10n.assistantCleanScanning, style: muted),
                    ),
                    TextButton(
                      key: const ValueKey('assistant-task-stop'),
                      onPressed: () => ref
                          .read(assistantControllerProvider.notifier)
                          .stopTask(item.id),
                      child: Text(l10n.assistantTaskStop),
                    ),
                  ],
                ),
                if (item.line case final line?)
                  Text(
                    line,
                    style: muted,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
              TaskStatus.cancelled => [
                Text(l10n.assistantGapStopped, style: muted),
              ],
              TaskStatus.failed => [
                Text(
                  l10n.assistantTaskFailed(item.error ?? ''),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.error,
                  ),
                ),
              ],
              TaskStatus.done when sections.isEmpty => [
                Text(l10n.assistantCleanNothing, style: muted),
              ],
              TaskStatus.done => [
                if (preview?.potential case final space?)
                  Text(
                    l10n.assistantCleanFound(space),
                    style: theme.textTheme.bodyMedium,
                  ),
                for (final MapEntry(key: section, value: found)
                    in sections.entries) ...[
                  const SizedBox(height: 6),
                  Text(section, style: theme.textTheme.labelLarge),
                  for (final entry in found)
                    Text(
                      entry.detail == null
                          ? entry.label
                          : '${entry.label}: ${entry.detail}',
                      style: muted,
                    ),
                ],
                if (preview?.systemSkipped ?? false) ...[
                  const SizedBox(height: 6),
                  Text(l10n.assistantCleanSystemSkipped, style: muted),
                ],
              ],
            },
          ],
        ),
      ),
    );
  }
}
