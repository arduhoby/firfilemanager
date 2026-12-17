import '../../core/ai/ai_models.dart';
import '../../core/storage/models/file_entry.dart';
import '../../core/storage/storage_provider.dart';
import 'assistant_context.dart';
import 'assistant_path_resolver.dart';
import 'assistant_tools.dart';

/// What the app makes of one tool call: an operation to show for approval,
/// or the reason it cannot be done.
sealed class AssistantPlan {
  const AssistantPlan();
}

/// Why a tool call cannot become an operation. The UI words it.
enum AssistantRefusalReason {
  unknownTool,
  missingArgument,
  notFound,
  notAFolder,
  remoteNotSupported,
  mixedSources,
  alreadyExists,
  invalidName,
}

class AssistantRefusal extends AssistantPlan {
  const AssistantRefusal(this.reason, [this.detail = '']);

  final AssistantRefusalReason reason;

  /// The path or name the reason is about.
  final String detail;

  @override
  String toString() => 'AssistantRefusal(${reason.name}: $detail)';
}

/// A checked operation, waiting for the user's approval.
sealed class AssistantProposal extends AssistantPlan {
  const AssistantProposal();
}

class TransferProposal extends AssistantProposal {
  const TransferProposal({
    required this.isMove,
    required this.sourceProvider,
    required this.sources,
    required this.destProvider,
    required this.destPath,
  });

  final bool isMove;
  final StorageProvider sourceProvider;
  final List<FileEntry> sources;
  final StorageProvider destProvider;
  final String destPath;
}

class RenameProposal extends AssistantProposal {
  const RenameProposal({
    required this.provider,
    required this.entry,
    required this.newName,
  });

  final StorageProvider provider;
  final FileEntry entry;
  final String newName;
}

class CreateFolderProposal extends AssistantProposal {
  const CreateFolderProposal({
    required this.provider,
    required this.parentPath,
    required this.name,
  });

  final StorageProvider provider;
  final String parentPath;
  final String name;
}

/// Checks a tool call against the real file system. Nothing is changed here.
class AssistantPlanner {
  AssistantPlanner(this.context) : _paths = AssistantPathResolver(context);

  final AssistantContext context;
  final AssistantPathResolver _paths;

  Future<AssistantPlan> plan(AiToolCall call) async {
    await _paths.prepare();
    final arguments = call.arguments;
    return switch (call.name) {
      AssistantTools.copy => _transfer(arguments, isMove: false),
      AssistantTools.move => _transfer(arguments, isMove: true),
      AssistantTools.rename => _rename(arguments),
      AssistantTools.createFolder => _createFolder(arguments),
      _ => AssistantRefusal(AssistantRefusalReason.unknownTool, call.name),
    };
  }

  Future<AssistantPlan> _transfer(
    Map<String, Object?> arguments, {
    required bool isMove,
  }) async {
    final rawSources = arguments['sources'];
    final sourceTexts = [
      if (rawSources is List)
        for (final source in rawSources)
          if (source is String && source.trim().isNotEmpty) source,
      if (rawSources is String && rawSources.trim().isNotEmpty) rawSources,
    ];
    final destinationText = arguments['destination'];
    if (sourceTexts.isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'sources',
      );
    }
    if (destinationText is! String || destinationText.trim().isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'destination',
      );
    }
    final sources = <ResolvedPath>[];
    for (final text in sourceTexts) {
      final refusal = _remoteRefusal(text);
      if (refusal != null) return refusal;
      final source = await _paths.existing(text);
      if (source == null) {
        return AssistantRefusal(AssistantRefusalReason.notFound, text);
      }
      sources.add(source);
    }
    final refusal = _remoteRefusal(destinationText);
    if (refusal != null) return refusal;
    final destination = await _paths.existing(destinationText);
    if (destination == null) {
      return AssistantRefusal(AssistantRefusalReason.notFound, destinationText);
    }
    if (!destination.entry!.isDirectory) {
      return AssistantRefusal(
        AssistantRefusalReason.notAFolder,
        destinationText,
      );
    }
    final sourceProvider = sources.first.provider;
    if (sources.any((source) => !identical(source.provider, sourceProvider))) {
      return const AssistantRefusal(AssistantRefusalReason.mixedSources);
    }
    return TransferProposal(
      isMove: isMove,
      sourceProvider: sourceProvider,
      sources: [for (final source in sources) source.entry!],
      destProvider: destination.provider,
      destPath: destination.path,
    );
  }

  Future<AssistantPlan> _rename(Map<String, Object?> arguments) async {
    final pathText = arguments['path'];
    final newName = arguments['new_name'];
    if (pathText is! String || pathText.trim().isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'path',
      );
    }
    if (newName is! String || newName.trim().isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'new_name',
      );
    }
    final name = newName.trim();
    if (!_isPlainName(name)) {
      return AssistantRefusal(AssistantRefusalReason.invalidName, name);
    }
    final refusal = _remoteRefusal(pathText);
    if (refusal != null) return refusal;
    final target = await _paths.existing(pathText);
    if (target == null) {
      return AssistantRefusal(AssistantRefusalReason.notFound, pathText);
    }
    final provider = target.provider;
    final newPath = provider.joinPath(provider.dirname(target.path), name);
    if (await _exists(provider, newPath)) {
      return AssistantRefusal(AssistantRefusalReason.alreadyExists, name);
    }
    return RenameProposal(
      provider: provider,
      entry: target.entry!,
      newName: name,
    );
  }

  Future<AssistantPlan> _createFolder(Map<String, Object?> arguments) async {
    final pathText = arguments['path'];
    if (pathText is! String || pathText.trim().isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'path',
      );
    }
    final refusal = _remoteRefusal(pathText);
    if (refusal != null) return refusal;
    final target = await _paths.creatable(pathText);
    if (target == null) {
      return AssistantRefusal(AssistantRefusalReason.notFound, pathText);
    }
    if (target.entry != null) {
      return AssistantRefusal(AssistantRefusalReason.alreadyExists, pathText);
    }
    final provider = target.provider;
    final name = provider.basename(target.path);
    if (!_isPlainName(name)) {
      return AssistantRefusal(AssistantRefusalReason.invalidName, name);
    }
    return CreateFolderProposal(
      provider: provider,
      parentPath: provider.dirname(target.path),
      name: name,
    );
  }

  static AssistantRefusal? _remoteRefusal(String text) =>
      AssistantPathResolver.isRemoteAddress(text)
      ? AssistantRefusal(AssistantRefusalReason.remoteNotSupported, text)
      : null;

  /// A file or folder name, not a path: no separators, not "." or "..".
  static bool _isPlainName(String name) =>
      name != '.' && name != '..' && !RegExp(r'[\\/:*?"<>|]').hasMatch(name);

  static Future<bool> _exists(StorageProvider provider, String path) async {
    try {
      await provider.stat(path);
      return true;
    } on StorageException catch (error) {
      if (error.code == StorageException.notFound) return false;
      rethrow;
    }
  }
}
