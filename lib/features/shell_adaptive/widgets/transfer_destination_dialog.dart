import 'package:flutter/material.dart';

import '../../../l10n/generated/app_localizations.dart' as gen;

/// Asks where a copy or move goes, starting from [initialDestPath]. Returns
/// the trimmed path, or null when cancelled.
Future<String?> showTransferDestinationDialog(
  BuildContext context, {
  required String title,
  required String buttonLabel,
  required String initialDestPath,
}) => showDialog<String>(
  context: context,
  builder: (_) => TransferDestinationDialog(
    title: title,
    buttonLabel: buttonLabel,
    initialDestPath: initialDestPath,
  ),
);

/// The dialog owns its text controller: it is disposed with the dialog,
/// after the closing animation, never while the field may still rebuild.
class TransferDestinationDialog extends StatefulWidget {
  const TransferDestinationDialog({
    super.key,
    required this.title,
    required this.buttonLabel,
    required this.initialDestPath,
  });

  final String title;
  final String buttonLabel;
  final String initialDestPath;

  @override
  State<TransferDestinationDialog> createState() =>
      _TransferDestinationDialogState();
}

class _TransferDestinationDialogState extends State<TransferDestinationDialog> {
  late final TextEditingController controller = TextEditingController(
    text: widget.initialDestPath,
  );

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = gen.AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final title = widget.title;
    final buttonLabel = widget.buttonLabel;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.drive_file_move_outline, color: theme.colorScheme.primary),
          const SizedBox(width: 8),
          Text(title),
        ],
      ),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Destination Path:',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              autofocus: true,
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHighest.withValues(
                  alpha: 0.5,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                prefixIcon: const Icon(Icons.folder_open, size: 20),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Please review the destination path before proceeding.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.actionCancel),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context, controller.text.trim()),
          icon: const Icon(Icons.check, size: 18),
          label: Text(buttonLabel),
        ),
      ],
    );
  }
}
