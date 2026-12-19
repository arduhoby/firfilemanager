import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/settings/settings_provider.dart';
import '../../core/storage/models/file_entry.dart';
import '../../core/storage/providers/local_provider.dart';
import '../../l10n/generated/app_localizations.dart';
import '../file_operations/file_operations_service.dart';

/// The model versions 1.4.x downloaded for their built-in assistant.
const oldModelFileName = 'Qwen3.5-4B-Q4_K_M.gguf';

/// Where those versions put it unless the settings named another folder.
final oldModelFolderProvider = Provider<Future<String> Function()>(
  (ref) =>
      () async =>
          p.join((await getApplicationSupportDirectory()).path, 'ai', 'models'),
);

/// What an older version downloaded and nothing uses any more: the model, or
/// the part of it that arrived. A model file the user chose is never listed.
final oldModelFilesProvider = FutureProvider.autoDispose<List<FileEntry>>((
  ref,
) async {
  final (folder, chosenFile) = ref.watch(
    settingsProvider.select((s) => (s.aiModelFolder, s.aiModelPath)),
  );
  final folders = {await ref.read(oldModelFolderProvider)(), ?folder};
  return [
    for (final folder in folders)
      for (final name in const [oldModelFileName, '$oldModelFileName.part'])
        if (File(p.join(folder, name)) case final file
            when FileSystemEntity.typeSync(file.path, followLinks: false) ==
                    FileSystemEntityType.file &&
                (chosenFile == null || !p.equals(chosenFile, file.path)))
          FileEntry(
            name: name,
            path: file.path,
            isDirectory: false,
            size: file.lengthSync(),
          ),
  ];
}, retry: (_, _) => null);

/// Offers to delete the old model; gone once there is none.
class OldModelRow extends ConsumerStatefulWidget {
  const OldModelRow({super.key});

  @override
  ConsumerState<OldModelRow> createState() => _OldModelRowState();
}

class _OldModelRowState extends ConsumerState<OldModelRow> {
  var _deleting = false;
  var _failed = false;

  Future<void> _delete(List<FileEntry> files) async {
    final l10n = AppLocalizations.of(context)!;
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.assistantOldModelAsk),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Text(
            '${[for (final file in files) file.path].join('\n')}\n\n'
            '${l10n.assistantOldModelPermanent}',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('assistant-old-model-confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.assistantOldModelDelete),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _deleting = true;
      _failed = false;
    });
    var failed = false;
    try {
      await ref
          .read(fileOperationsServiceProvider.notifier)
          .delete(provider: LocalProvider(), entries: files);
    } on Exception catch (error) {
      debugPrint('OLD MODEL NOT DELETED: $error');
      failed = true;
    }
    if (!mounted) return;
    ref.invalidate(oldModelFilesProvider);
    setState(() {
      _deleting = false;
      _failed = failed;
    });
  }

  @override
  Widget build(BuildContext context) {
    final files = ref.watch(oldModelFilesProvider).value ?? const [];
    if (files.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context)!;
    final bytes = files.fold(0, (sum, file) => sum + file.size);
    return ListTile(
      key: const ValueKey('assistant-old-model'),
      dense: true,
      visualDensity: VisualDensity.compact,
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.assistantOldModel((bytes / 1e9).toStringAsFixed(1))),
      subtitle: Text(
        _failed ? l10n.assistantOldModelFailed : l10n.assistantOldModelHint,
      ),
      trailing: TextButton(
        onPressed: _deleting ? null : () => unawaited(_delete(files)),
        child: Text(l10n.assistantOldModelDelete),
      ),
    );
  }
}
