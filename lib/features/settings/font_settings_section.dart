import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/system_font_service.dart';
import '../../core/settings/settings_provider.dart';
import '../../core/theme/app_fonts.dart';
import '../../l10n/generated/app_localizations.dart';
import 'font_picker_dialog.dart';

/// Settings rows for the menu font and the file-list font: a family button
/// that opens the picker and a size stepper. Changes apply at once.
class FontSettingsSection extends ConsumerWidget {
  const FontSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    Future<void> pick({
      required String title,
      required String defaultLabel,
      required String? current,
      required Future<void> Function(String? family) apply,
    }) async {
      final result = await showFontPicker(
        context,
        title: title,
        families: ref.read(systemFontFamiliesProvider.future),
        defaultLabel: defaultLabel,
        current: current,
      );
      if (result != null) await apply(result.family);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _FontRow(
          key: const ValueKey('font-menu'),
          label: l10n.fontMenuLabel,
          family: settings.menuFontFamily,
          familyLabel: settings.menuFontFamily ?? l10n.fontSystemDefault,
          size: settings.menuFontSize,
          onPickFamily: () => unawaited(
            pick(
              title: l10n.fontMenuPickerTitle,
              defaultLabel: l10n.fontSystemDefault,
              current: settings.menuFontFamily,
              apply: (family) => notifier.setMenuFont(
                family: family,
                size: settings.menuFontSize,
              ),
            ),
          ),
          onSize: (size) => unawaited(
            notifier.setMenuFont(family: settings.menuFontFamily, size: size),
          ),
        ),
        const SizedBox(height: 6),
        _FontRow(
          key: const ValueKey('font-panel'),
          label: l10n.fontPanelLabel,
          family: settings.panelFontFamily ?? settings.menuFontFamily,
          familyLabel: settings.panelFontFamily ?? l10n.fontSameAsMenu,
          size: settings.panelFontSize,
          onPickFamily: () => unawaited(
            pick(
              title: l10n.fontPanelPickerTitle,
              defaultLabel: l10n.fontSameAsMenu,
              current: settings.panelFontFamily,
              apply: (family) => notifier.setPanelFont(
                family: family,
                size: settings.panelFontSize,
              ),
            ),
          ),
          onSize: (size) => unawaited(
            notifier.setPanelFont(family: settings.panelFontFamily, size: size),
          ),
        ),
      ],
    );
  }
}

class _FontRow extends StatelessWidget {
  const _FontRow({
    super.key,
    required this.label,
    required this.family,
    required this.familyLabel,
    required this.size,
    required this.onPickFamily,
    required this.onSize,
  });

  final String label;
  final String? family;
  final String familyLabel;
  final double size;
  final VoidCallback onPickFamily;
  final ValueChanged<double> onSize;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final step = size.round();
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(label, style: theme.textTheme.bodyMedium),
        ),
        Expanded(
          child: OutlinedButton(
            onPressed: onPickFamily,
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
            child: Text(
              familyLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(fontFamily: family),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: '${l10n.fontSizeLabel} −',
          visualDensity: VisualDensity.compact,
          onPressed: step > AppFonts.minSize ? () => onSize(step - 1) : null,
          icon: const Icon(Icons.remove_rounded, size: 16),
        ),
        SizedBox(
          width: 28,
          child: Text(
            '$step',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium,
          ),
        ),
        IconButton(
          tooltip: '${l10n.fontSizeLabel} +',
          visualDensity: VisualDensity.compact,
          onPressed: step < AppFonts.maxSize ? () => onSize(step + 1) : null,
          icon: const Icon(Icons.add_rounded, size: 16),
        ),
      ],
    );
  }
}
