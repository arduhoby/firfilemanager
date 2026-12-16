import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';

/// The picked font: a [family], or null for the default entry.
class FontPickerResult {
  const FontPickerResult(this.family);

  final String? family;
}

/// Shows a searchable list of [families], each name drawn in its own font.
/// The first entry, [defaultLabel], returns a null family. Returns null when
/// cancelled.
Future<FontPickerResult?> showFontPicker(
  BuildContext context, {
  required String title,
  required Future<List<String>> families,
  required String defaultLabel,
  String? current,
}) => showDialog<FontPickerResult>(
  context: context,
  builder: (_) => FontPickerDialog(
    title: title,
    families: families,
    defaultLabel: defaultLabel,
    current: current,
  ),
);

class FontPickerDialog extends StatefulWidget {
  const FontPickerDialog({
    super.key,
    required this.title,
    required this.families,
    required this.defaultLabel,
    this.current,
  });

  final String title;
  final Future<List<String>> families;
  final String defaultLabel;
  final String? current;

  @override
  State<FontPickerDialog> createState() => _FontPickerDialogState();
}

class _FontPickerDialogState extends State<FontPickerDialog> {
  String _query = '';

  void _pick(String? family) =>
      Navigator.of(context).pop(FontPickerResult(family));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);

    return Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              TextField(
                autofocus: true,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  hintText: l10n.fontSearchHint,
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 8),
              _FontTile(
                label: widget.defaultLabel,
                family: null,
                selected: widget.current == null,
                onTap: () => _pick(null),
              ),
              const Divider(),
              Expanded(
                child: FutureBuilder<List<String>>(
                  future: widget.families,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      );
                    }
                    final all = snapshot.data ?? const <String>[];
                    if (all.isEmpty) {
                      return _Note(l10n.fontListUnavailable);
                    }
                    final needle = _query.trim().toLowerCase();
                    final matches = needle.isEmpty
                        ? all
                        : [
                            for (final family in all)
                              if (family.toLowerCase().contains(needle)) family,
                          ];
                    if (matches.isEmpty) return _Note(l10n.fontNoMatch);
                    return ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, index) => _FontTile(
                        label: matches[index],
                        family: matches[index],
                        selected: matches[index] == widget.current,
                        onTap: () => _pick(matches[index]),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.actionCancel),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FontTile extends StatelessWidget {
  const _FontTile({
    required this.label,
    required this.family,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String? family;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: selected ? scheme.secondaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  // Each name previews its own font.
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontFamily: family,
                    color: selected ? scheme.onSecondaryContainer : null,
                  ),
                ),
              ),
              if (selected)
                Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: scheme.onSecondaryContainer,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
