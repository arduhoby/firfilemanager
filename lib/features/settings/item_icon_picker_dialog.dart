import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/icons/item_icons.dart';
import '../../core/settings/settings_provider.dart';
import '../../l10n/generated/app_localizations.dart';

/// What the picker returned: a [choice], or null for "restore the default".
class ItemIconPickerResult {
  const ItemIconPickerResult(this.choice);

  final ItemIconChoice? choice;
}

/// Shows the icon picker for one item. Returns null when cancelled.
Future<ItemIconPickerResult?> showItemIconPicker(
  BuildContext context, {
  required String itemName,
  required ItemIconOption defaultIcon,
  required Color defaultColor,
  ItemIconChoice? current,
}) => showDialog<ItemIconPickerResult>(
  context: context,
  builder: (_) => ItemIconPickerDialog(
    itemName: itemName,
    defaultIcon: defaultIcon,
    defaultColor: defaultColor,
    current: current,
  ),
);

/// Opens the picker for the item at [key] and stores the result, so the
/// drive bar and the sidebar both show it.
Future<void> changeItemIcon(
  BuildContext context,
  WidgetRef ref, {
  required String key,
  required String itemName,
  required ItemIconOption defaultIcon,
  required Color defaultColor,
}) async {
  final result = await showItemIconPicker(
    context,
    itemName: itemName,
    defaultIcon: defaultIcon,
    defaultColor: defaultColor,
    current: ref.read(settingsProvider).itemIcons[key],
  );
  if (result == null) return;
  await ref.read(settingsProvider.notifier).setItemIcon(key, result.choice);
}

class ItemIconPickerDialog extends StatefulWidget {
  const ItemIconPickerDialog({
    super.key,
    required this.itemName,
    required this.defaultIcon,
    required this.defaultColor,
    this.current,
  });

  final String itemName;
  final ItemIconOption defaultIcon;
  final Color defaultColor;
  final ItemIconChoice? current;

  @override
  State<ItemIconPickerDialog> createState() => _ItemIconPickerDialogState();
}

class _ItemIconPickerDialogState extends State<ItemIconPickerDialog> {
  late String _iconId;
  int? _colorValue;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final current = widget.current;
    _iconId = current != null && ItemIconCatalog.byId(current.iconId) != null
        ? current.iconId
        : widget.defaultIcon.id;
    _colorValue = current?.colorValue;
  }

  Color get _color =>
      _colorValue == null ? widget.defaultColor : Color(_colorValue!);

  void _save() {
    final isDefault = _iconId == widget.defaultIcon.id && _colorValue == null;
    Navigator.of(context).pop(
      ItemIconPickerResult(
        isDefault
            ? null
            : ItemIconChoice(iconId: _iconId, colorValue: _colorValue),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locale = Localizations.localeOf(context);
    final matches = ItemIconCatalog.search(_query);
    final selected = ItemIconCatalog.byId(_iconId) ?? widget.defaultIcon;

    return Dialog(
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: _color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(selected.icon, color: _color, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.itemName,
                          style: theme.textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          l10n.itemIconChangeAction,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                autofocus: true,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  hintText: l10n.itemIconSearchHint,
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: matches.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(
                          l10n.itemIconNoMatch,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : GridView.builder(
                        shrinkWrap: true,
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                              maxCrossAxisExtent: 48,
                              mainAxisSpacing: 4,
                              crossAxisSpacing: 4,
                            ),
                        itemCount: matches.length,
                        itemBuilder: (context, index) {
                          final option = matches[index];
                          final isSelected = option.id == _iconId;
                          return Tooltip(
                            message: option.labelFor(locale),
                            waitDuration: const Duration(milliseconds: 400),
                            child: Material(
                              color: isSelected
                                  ? scheme.secondaryContainer
                                  : Colors.transparent,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(
                                  color: isSelected
                                      ? scheme.secondary
                                      : Colors.transparent,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                onTap: () =>
                                    setState(() => _iconId = option.id),
                                child: Icon(
                                  option.icon,
                                  size: 22,
                                  color: isSelected
                                      ? scheme.onSecondaryContainer
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 14),
              Text(l10n.itemIconColor, style: theme.textTheme.labelLarge),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _SwatchDot(
                    color: widget.defaultColor,
                    label: l10n.itemIconDefaultColor,
                    selected: _colorValue == null,
                    showsDefault: true,
                    onTap: () => setState(() => _colorValue = null),
                  ),
                  for (final swatch in ItemIconCatalog.swatches)
                    _SwatchDot(
                      color: swatch.color,
                      label: swatch.labelFor(locale),
                      selected: _colorValue == swatch.color.toARGB32(),
                      onTap: () =>
                          setState(() => _colorValue = swatch.color.toARGB32()),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              // Wraps onto two lines when the window or the font is too wide.
              OverflowBar(
                alignment: MainAxisAlignment.end,
                overflowAlignment: OverflowBarAlignment.end,
                spacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(const ItemIconPickerResult(null)),
                    child: Text(l10n.itemIconReset),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l10n.actionCancel),
                  ),
                  FilledButton(onPressed: _save, child: Text(l10n.actionSave)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SwatchDot extends StatelessWidget {
  const _SwatchDot({
    required this.color,
    required this.label,
    required this.selected,
    required this.onTap,
    this.showsDefault = false,
  });

  final Color color;
  final String label;
  final bool selected;
  final bool showsDefault;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: label,
      waitDuration: const Duration(milliseconds: 400),
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: InkResponse(
          onTap: onTap,
          radius: 18,
          child: Container(
            width: 28,
            height: 28,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? scheme.onSurface : Colors.transparent,
                width: 2,
              ),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: showsDefault
                  ? Icon(
                      Icons.auto_awesome_rounded,
                      size: 12,
                      color: scheme.surface,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
