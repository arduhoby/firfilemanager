import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../settings/settings_dialog.dart';

/// The installed version, e.g. `v1.3.0`, drawn quietly in the bottom-right
/// corner of the main window. It ignores the pointer, so it never blocks a
/// click on what lies under it.
class AppVersionLabel extends ConsumerWidget {
  const AppVersionLabel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(packageInfoProvider).value?.version;
    if (version == null || version.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return IgnorePointer(
      child: Text(
        'v$version',
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
