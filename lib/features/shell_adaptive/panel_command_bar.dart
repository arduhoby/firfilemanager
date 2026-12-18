import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../file_operations/file_operations_state.dart';
import 'panel_command_controller.dart';

/// Compact, per-panel terminal line. It intentionally owns only text-field
/// focus/history navigation; execution and output live in [panelCommandProvider]
/// so panels remain independent when their widgets are rebuilt.
class PanelCommandBar extends ConsumerStatefulWidget {
  const PanelCommandBar({super.key, required this.panelId});

  final PanelId panelId;

  @override
  ConsumerState<PanelCommandBar> createState() => _PanelCommandBarState();
}

class _PanelCommandBarState extends ConsumerState<PanelCommandBar> {
  final _textController = TextEditingController();
  final _focusNode = FocusNode();
  int? _historyIndex;

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(panelCommandProvider(widget.panelId));
    final panelPath = ref.watch(
      panelStateProvider(
        widget.panelId,
      ).select((panel) => panel.activeTab.currentPath),
    );
    final controller = ref.read(panelCommandProvider(widget.panelId).notifier);
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: .45),
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (state.isExpanded)
            SizedBox(
              height: 124,
              child: SelectionArea(
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  itemCount: state.output.length,
                  itemBuilder: (context, index) => Text(
                    state.output[index],
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      color: state.output[index].startsWith('Hata:')
                          ? scheme.error
                          : null,
                    ),
                  ),
                ),
              ),
            ),
          Row(
            children: [
              IconButton(
                tooltip: state.isExpanded ? 'Çıktıyı gizle' : 'Çıktıyı göster',
                icon: Icon(
                  state.isExpanded ? Icons.expand_more : Icons.terminal_rounded,
                  size: 19,
                ),
                onPressed: () => controller.setExpanded(!state.isExpanded),
              ),
              Expanded(
                child: Focus(
                  onKeyEvent: (_, event) {
                    if (event is! KeyDownEvent) return KeyEventResult.ignored;
                    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
                      _selectHistory(-1, state.history);
                      return KeyEventResult.handled;
                    }
                    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
                      _selectHistory(1, state.history);
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: TextField(
                    controller: _textController,
                    focusNode: _focusNode,
                    enabled: !state.isRunning,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: '! komut veya help',
                      prefixText: '$panelPath > ',
                      prefixStyle: TextStyle(
                        color: scheme.primary,
                        fontSize: 12,
                      ),
                    ),
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _submit(controller),
                  ),
                ),
              ),
              if (state.isRunning)
                IconButton(
                  tooltip: 'İptal et',
                  icon: const Icon(Icons.stop_circle_outlined, size: 19),
                  onPressed: controller.cancel,
                )
              else
                IconButton(
                  tooltip: 'Çalıştır',
                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                  onPressed: () => _submit(controller),
                ),
              IconButton(
                tooltip: 'Çıktıyı temizle',
                icon: const Icon(Icons.cleaning_services_outlined, size: 18),
                onPressed: controller.clearOutput,
              ),
            ],
          ),
          if (state.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  state.error!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: scheme.error, fontSize: 11),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _submit(PanelCommandController controller) async {
    final value = _textController.text;
    if (value.trim().isEmpty) return;
    _textController.clear();
    _historyIndex = null;
    await controller.execute(value, confirm: _confirm);
    if (mounted) _focusNode.requestFocus();
  }

  void _selectHistory(int delta, List<String> history) {
    if (history.isEmpty) return;
    final current = _historyIndex ?? history.length;
    final next = (current + delta).clamp(0, history.length);
    setState(() => _historyIndex = next == history.length ? null : next);
    _textController.value = TextEditingValue(
      text: next == history.length ? '' : history[next],
      selection: TextSelection.collapsed(
        offset: next == history.length ? 0 : history[next].length,
      ),
    );
  }

  Future<bool> _confirm(PanelCommandConfirmationRequest request) async {
    if (!mounted) return false;
    final isShell = request.kind == PanelCommandConfirmationKind.shell;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            icon: Icon(
              isShell
                  ? Icons.warning_amber_rounded
                  : Icons.delete_forever_outlined,
            ),
            title: Text(
              isShell
                  ? 'Sistem komutu çalıştırılsın mı?'
                  : 'Silme işlemini onayla',
            ),
            content: Text('${request.message}\n\n${request.command}'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Vazgeç'),
              ),
              FilledButton(
                style: isShell
                    ? null
                    : FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.error,
                      ),
                onPressed: () => Navigator.pop(context, true),
                child: Text(isShell ? 'Çalıştır' : 'Sil'),
              ),
            ],
          ),
        ) ??
        false;
  }
}
