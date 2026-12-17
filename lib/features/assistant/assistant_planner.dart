import '../../core/ai/ai_models.dart';
import '../../core/platform/mole.dart';
import '../../core/platform/package_manager.dart';
import '../../core/storage/models/connection_profile.dart';
import '../../core/storage/models/file_entry.dart';
import '../../core/storage/storage_provider.dart';
import '../file_operations/archive_models.dart';
import '../file_operations/sync_job_models.dart';
import 'assistant_connection.dart';
import 'assistant_context.dart';
import 'assistant_file_search.dart';
import 'assistant_path_resolver.dart';
import 'assistant_schedule.dart';
import 'assistant_settings.dart';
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

  /// The schedule's time, day or date could not be used.
  invalidSchedule,

  /// No saved job has this name.
  jobNotFound,

  /// A saved job already has this name.
  jobNameTaken,

  /// The destination is the source or inside it.
  sameFolder,

  /// The connection type is missing or unknown.
  unknownConnectionType,

  /// A server connection without a usable address.
  invalidAddress,

  /// The port is not a number from 1 to 65535.
  invalidPort,

  /// The same connection is already saved.
  connectionExists,

  /// Not a setting the assistant can change.
  unknownSetting,

  /// A value the setting cannot take.
  invalidSettingValue,

  /// The setting already has this value.
  settingUnchanged,

  /// A search with nothing to look for.
  emptySearch,

  /// This computer has no package manager the app can use.
  noPackageManager,

  /// No package has this name.
  packageNotFound,

  /// The program is already installed.
  alreadyInstalled,

  /// Mole, which cleans and removes apps, is not installed.
  noMole,

  /// No installed app has this name.
  appNotFound,

  /// Several installed apps fit the name; the detail lists them.
  appAmbiguous,

  /// Archives are made and opened only on this computer.
  archiveNotLocal,

  /// After the exclusions nothing is left to archive.
  nothingToArchive,

  /// The file is not a zip, tar or tar.gz archive.
  notAnArchive,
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

/// A file operation; it runs through the operation engine.
sealed class FileOperationProposal extends AssistantProposal {
  const FileOperationProposal();
}

/// A saved job to create or run; it goes through SmartSync.
sealed class SyncJobProposal extends AssistantProposal {
  const SyncJobProposal();
}

class TransferProposal extends FileOperationProposal {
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

class RenameProposal extends FileOperationProposal {
  const RenameProposal({
    required this.provider,
    required this.entry,
    required this.newName,
  });

  final StorageProvider provider;
  final FileEntry entry;
  final String newName;
}

class CreateFolderProposal extends FileOperationProposal {
  const CreateFolderProposal({
    required this.provider,
    required this.parentPath,
    required this.name,
  });

  final StorageProvider provider;
  final String parentPath;
  final String name;
}

/// Packs [sources] into [destPath]/[archiveName] with [format]'s extension.
class CompressProposal extends FileOperationProposal {
  const CompressProposal({
    required this.provider,
    required this.sources,
    required this.destPath,
    required this.archiveName,
    required this.format,
    this.excluded = const [],
  });

  final StorageProvider provider;
  final List<FileEntry> sources;
  final String destPath;

  /// Without the extension.
  final String archiveName;
  final ArchiveFormat format;

  /// The names left out of the folder, for the card.
  final List<String> excluded;

  String get fileName => '$archiveName${archiveExtension(format)}';
}

/// Opens [archive] into a new folder named after it inside [destPath].
class ExtractProposal extends FileOperationProposal {
  const ExtractProposal({
    required this.provider,
    required this.archive,
    required this.destPath,
  });

  final StorageProvider provider;
  final FileEntry archive;
  final String destPath;
}

String archiveExtension(ArchiveFormat format) => switch (format) {
  ArchiveFormat.zip => '.zip',
  ArchiveFormat.tar => '.tar',
  ArchiveFormat.tarGz => '.tar.gz',
};

/// A saved job that synchronizes [sourcePath] into [destinationPath], by
/// hand or on [schedule].
class SaveSyncJobProposal extends SyncJobProposal {
  const SaveSyncJobProposal({
    required this.name,
    required this.sourceProvider,
    required this.sourcePath,
    required this.destinationProvider,
    required this.destinationPath,
    required this.schedule,
  });

  final String name;
  final StorageProvider sourceProvider;
  final String sourcePath;
  final StorageProvider destinationProvider;
  final String destinationPath;
  final SyncSchedule schedule;
}

/// Runs a saved job now.
class RunSyncJobProposal extends SyncJobProposal {
  const RunSyncJobProposal(this.job);

  final SyncJob job;
}

/// Help with a connection: the user finishes and saves it, or allows a
/// scan of the local network.
sealed class ConnectionProposal extends AssistantProposal {
  const ConnectionProposal();
}

/// A new connection, filled in as far as the model could; the connection
/// form opens with it and the user types the password there.
class ConnectionDraftProposal extends ConnectionProposal {
  const ConnectionDraftProposal(this.draft);

  final ConnectionProfile draft;
}

/// Looks for file servers (FTP, SFTP, WebDAV, SMB) on the local network.
class ScanNetworkProposal extends ConnectionProposal {
  const ScanNetworkProposal();
}

/// Cleans what a Mole preview found, moving it to the Trash.
class CleanProposal extends AssistantProposal {
  const CleanProposal(this.mole, this.preview);

  final Mole mole;
  final CleanPreview preview;
}

/// Removes an app and its leftovers to the Trash with Mole.
class UninstallAppProposal extends AssistantProposal {
  const UninstallAppProposal(this.mole, this.preview);

  final Mole mole;
  final UninstallPreview preview;
}

/// Installs a program with the system's package manager.
class InstallPackageProposal extends AssistantProposal {
  const InstallPackageProposal(this.manager, this.package);

  final PackageManager manager;
  final PackageInfo package;

  /// The exact command that will run, as the card shows it.
  List<String> get command => manager.installCommand(package);
}

/// A change to one of the app's settings.
class SettingProposal extends AssistantProposal {
  const SettingProposal(this.change);

  final SettingChange change;
}

/// Reading that takes a while (it walks a folder tree). It changes nothing,
/// so it starts at once; the user can stop it.
/// Work that only reads, so it starts at once and can be stopped.
sealed class AssistantTask extends AssistantPlan {
  const AssistantTask();
}

/// A task that walks a folder tree.
sealed class FolderTask extends AssistantTask {
  const FolderTask({required this.provider, required this.root});

  final StorageProvider provider;
  final String root;
}

/// Mole's preview of what a cleanup would remove.
class CleanScanTask extends AssistantTask {
  const CleanScanTask(this.mole);

  final Mole mole;
}

class FileSearchTask extends FolderTask {
  const FileSearchTask({
    required super.provider,
    required super.root,
    required this.query,
  });

  final FileQuery query;
}

class DiskAnalysisTask extends FolderTask {
  const DiskAnalysisTask({required super.provider, required super.root});
}

/// What the app can show at once: it reads, it changes nothing.
sealed class AssistantInfo extends AssistantPlan {
  const AssistantInfo();
}

class SyncJobListInfo extends AssistantInfo {
  const SyncJobListInfo(this.jobs);

  final List<SyncJob> jobs;
}

/// Programs a package manager offers for a search.
class PackageListInfo extends AssistantInfo {
  const PackageListInfo(this.manager, this.query, this.packages);

  final PackageManager manager;
  final String query;
  final List<PackageInfo> packages;
}

/// The saved connections, without anything secret.
class ConnectionListInfo extends AssistantInfo {
  const ConnectionListInfo(this.connections);

  final List<ConnectionProfile> connections;
}

class SyncReportInfo extends AssistantInfo {
  const SyncReportInfo(this.report, {this.jobName});

  /// Null when the job has not run yet.
  final SyncRunReport? report;
  final String? jobName;
}

/// Checks a tool call against the real file system. Nothing is changed here.
class AssistantPlanner {
  AssistantPlanner(this.context, {DateTime Function()? now})
    : _paths = AssistantPathResolver(context),
      _now = now ?? DateTime.now;

  final AssistantContext context;
  final AssistantPathResolver _paths;
  final DateTime Function() _now;

  Future<AssistantPlan> plan(AiToolCall call) async {
    await _paths.prepare();
    final arguments = call.arguments;
    return switch (call.name) {
      AssistantTools.copy => _transfer(arguments, isMove: false),
      AssistantTools.move => _transfer(arguments, isMove: true),
      AssistantTools.rename => _rename(arguments),
      AssistantTools.createFolder => _createFolder(arguments),
      AssistantTools.compress => _compress(arguments),
      AssistantTools.extract => _extract(arguments),
      AssistantTools.saveJob => _saveJob(arguments),
      AssistantTools.runJob => Future.value(_runJob(arguments)),
      AssistantTools.listJobs => Future.value(
        SyncJobListInfo(context.syncJobs),
      ),
      AssistantTools.showReport => Future.value(_report(arguments)),
      AssistantTools.prepareConnection => Future.value(
        _prepareConnection(arguments),
      ),
      AssistantTools.listConnections => Future.value(
        ConnectionListInfo(context.connections),
      ),
      AssistantTools.scanNetwork => Future.value(const ScanNetworkProposal()),
      AssistantTools.changeSetting => Future.value(_changeSetting(arguments)),
      AssistantTools.findFiles => _findFiles(arguments),
      AssistantTools.analyzeDisk => _analyzeDisk(arguments),
      AssistantTools.searchPackages => _searchPackages(arguments),
      AssistantTools.installPackage => _installPackage(arguments),
      AssistantTools.cleanUp => _cleanUp(),
      AssistantTools.uninstallApp => _uninstallApp(arguments),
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

  Future<AssistantPlan> _compress(Map<String, Object?> arguments) async {
    final sourceTexts = _strings(arguments['sources']);
    if (sourceTexts.isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'sources',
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
      if (!identical(source.provider, context.local)) {
        return AssistantRefusal(AssistantRefusalReason.archiveNotLocal, text);
      }
      sources.add(source);
    }
    final provider = context.local;
    // Each exclusion as written, and without a "klasörü" the model added.
    final patterns = [
      for (final text in _strings(arguments['exclude']))
        if (_excludedForms(text) case final forms when forms.isNotEmpty)
          (text.trim(), forms),
    ];
    // "The files in the folder": its items, so some can be left out.
    final contents = arguments['contents_only'] == true || patterns.isNotEmpty;
    final entries = <FileEntry>[];
    final excluded = <String>[];
    final unused = {for (final (text, _) in patterns) text};
    for (final source in sources) {
      if (!contents || !source.entry!.isDirectory) {
        entries.add(source.entry!);
        continue;
      }
      for (final child in await provider.list(source.path)) {
        final hits = [
          for (final (text, forms) in patterns)
            if (forms.any((form) => _matches(form, child.name))) text,
        ];
        if (hits.isEmpty) {
          entries.add(child);
        } else {
          excluded.add(child.name);
          unused.removeAll(hits);
        }
      }
    }
    if (unused.isNotEmpty) {
      return AssistantRefusal(AssistantRefusalReason.notFound, unused.first);
    }
    if (entries.isEmpty) {
      return const AssistantRefusal(AssistantRefusalReason.nothingToArchive);
    }
    final first = sources.first;
    final String destPath;
    final destinationText = arguments['destination'];
    if (destinationText is String && destinationText.trim().isNotEmpty) {
      final destination = await _paths.existing(destinationText);
      if (destination == null) {
        return AssistantRefusal(
          AssistantRefusalReason.notFound,
          destinationText,
        );
      }
      if (!identical(destination.provider, provider)) {
        return AssistantRefusal(
          AssistantRefusalReason.archiveNotLocal,
          destinationText,
        );
      }
      if (!destination.entry!.isDirectory) {
        return AssistantRefusal(
          AssistantRefusalReason.notAFolder,
          destinationText,
        );
      }
      destPath = destination.path;
    } else if (contents && first.entry!.isDirectory) {
      // "Into the same folder": beside the files it holds.
      destPath = first.path;
    } else {
      destPath = provider.dirname(first.path);
    }
    final format = switch (arguments['format']) {
      'tar' => ArchiveFormat.tar,
      'tar.gz' || 'tgz' || 'targz' => ArchiveFormat.tarGz,
      _ => ArchiveFormat.zip,
    };
    var name = arguments['name'] is String
        ? (arguments['name']! as String).trim()
        : '';
    if (name.isEmpty) {
      name = sources.length == 1
          ? _withoutExtension(first.entry!.name, first.entry!.isDirectory)
          : 'arsiv';
    }
    for (final extension in ['.tar.gz', '.tgz', '.zip', '.tar']) {
      if (name.toLowerCase().endsWith(extension)) {
        name = name.substring(0, name.length - extension.length);
        break;
      }
    }
    if (name.isEmpty || !_isPlainName(name)) {
      return AssistantRefusal(AssistantRefusalReason.invalidName, name);
    }
    final proposal = CompressProposal(
      provider: provider,
      sources: entries,
      destPath: destPath,
      archiveName: name,
      format: format,
      excluded: excluded,
    );
    if (await _exists(
      provider,
      provider.joinPath(destPath, proposal.fileName),
    )) {
      return AssistantRefusal(
        AssistantRefusalReason.alreadyExists,
        proposal.fileName,
      );
    }
    return proposal;
  }

  Future<AssistantPlan> _extract(Map<String, Object?> arguments) async {
    final archiveText = arguments['archive'];
    if (archiveText is! String || archiveText.trim().isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'archive',
      );
    }
    final refusal = _remoteRefusal(archiveText);
    if (refusal != null) return refusal;
    final archive = await _paths.existing(archiveText);
    if (archive == null) {
      return AssistantRefusal(AssistantRefusalReason.notFound, archiveText);
    }
    if (!identical(archive.provider, context.local)) {
      return AssistantRefusal(
        AssistantRefusalReason.archiveNotLocal,
        archiveText,
      );
    }
    final lower = archive.entry!.name.toLowerCase();
    if (archive.entry!.isDirectory ||
        !['.zip', '.tar', '.tar.gz', '.tgz'].any(lower.endsWith)) {
      return AssistantRefusal(
        AssistantRefusalReason.notAnArchive,
        archive.entry!.name,
      );
    }
    final provider = context.local;
    var destPath = provider.dirname(archive.path);
    final destinationText = arguments['destination'];
    if (destinationText is String && destinationText.trim().isNotEmpty) {
      final destination = await _paths.existing(destinationText);
      if (destination == null) {
        return AssistantRefusal(
          AssistantRefusalReason.notFound,
          destinationText,
        );
      }
      if (!identical(destination.provider, provider)) {
        return AssistantRefusal(
          AssistantRefusalReason.archiveNotLocal,
          destinationText,
        );
      }
      if (!destination.entry!.isDirectory) {
        return AssistantRefusal(
          AssistantRefusalReason.notAFolder,
          destinationText,
        );
      }
      destPath = destination.path;
    }
    return ExtractProposal(
      provider: provider,
      archive: archive.entry!,
      destPath: destPath,
    );
  }

  static List<String> _strings(Object? raw) => [
    if (raw is List)
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty) item,
    if (raw is String && raw.trim().isNotEmpty) raw,
  ];

  /// A name, or a pattern with "*" and "?", compared without case.
  static bool _matches(String pattern, String name) {
    final wanted = pattern.toLowerCase();
    final actual = name.toLowerCase();
    if (!wanted.contains('*') && !wanted.contains('?')) {
      return wanted == actual;
    }
    final regex = RegExp(
      '^${RegExp.escape(wanted).replaceAll(r'\*', '.*').replaceAll(r'\?', '.')}\$',
    );
    return regex.hasMatch(actual);
  }

  /// The names an exclusion may mean: "eski/" or "'eski'" is "eski", and
  /// "eski klasörü" is that name or, more likely, "eski".
  static List<String> _excludedForms(String raw) {
    final name = raw
        .trim()
        .replaceAll(RegExp(r'''^["'“”]+|["'“”]+$'''), '')
        .replaceAll(RegExp(r'[\\/]+$'), '');
    if (name.isEmpty) return const [];
    final stripped = name.replaceFirst(
      RegExp(
        r'\s+(klasör|klasor|dizin|dosya|folder|file)\S*$',
        caseSensitive: false,
      ),
      '',
    );
    return {name, if (stripped.isNotEmpty) stripped}.toList();
  }

  static String _withoutExtension(String name, bool isDirectory) {
    if (isDirectory) return name;
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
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

  Future<AssistantPlan> _saveJob(Map<String, Object?> arguments) async {
    final sourceText = arguments['source'];
    final destinationText = arguments['destination'];
    if (sourceText is! String || sourceText.trim().isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'source',
      );
    }
    if (destinationText is! String || destinationText.trim().isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'destination',
      );
    }
    final SyncSchedule schedule;
    switch (parseAssistantSchedule(arguments, _now())) {
      case ValidSchedule(schedule: final parsed):
        schedule = parsed;
      case InvalidSchedule(:final detail):
        return AssistantRefusal(AssistantRefusalReason.invalidSchedule, detail);
    }
    final folders = <ResolvedPath>[];
    for (final text in [sourceText, destinationText]) {
      final refusal = _remoteRefusal(text);
      if (refusal != null) return refusal;
      final folder = await _paths.existing(text);
      if (folder == null) {
        return AssistantRefusal(AssistantRefusalReason.notFound, text);
      }
      if (!folder.entry!.isDirectory) {
        return AssistantRefusal(AssistantRefusalReason.notAFolder, text);
      }
      folders.add(folder);
    }
    final [source, destination] = folders;
    if (identical(source.provider, destination.provider)) {
      final provider = source.provider;
      final from = provider.normalizePath(source.path);
      final to = provider.normalizePath(destination.path);
      if (to == from || to.startsWith(provider.joinPath(from, ''))) {
        return AssistantRefusal(
          AssistantRefusalReason.sameFolder,
          destinationText,
        );
      }
    }
    final nameText = arguments['name'];
    // Small models write names like "Resimler_Yedekleme".
    final name = nameText is String && nameText.trim().isNotEmpty
        ? nameText.replaceAll('_', ' ').trim()
        : '${source.provider.basename(source.path)} → '
              '${destination.provider.basename(destination.path)}';
    if (_findJob(name) case final existing?) {
      if (existing.name.toLowerCase() == name.toLowerCase()) {
        return AssistantRefusal(AssistantRefusalReason.jobNameTaken, name);
      }
    }
    return SaveSyncJobProposal(
      name: name,
      sourceProvider: source.provider,
      sourcePath: source.path,
      destinationProvider: destination.provider,
      destinationPath: destination.path,
      schedule: schedule,
    );
  }

  /// The folder a search or analysis looks in: the one named, or the
  /// active panel's.
  Future<Object> _scope(Map<String, Object?> arguments) async {
    final text = arguments['folder'];
    if (text is! String || text.trim().isEmpty) {
      return AssistantTaskScope(context.active.provider, context.active.path);
    }
    final refusal = _remoteRefusal(text);
    if (refusal != null) return refusal;
    final resolved = await _paths.existing(text);
    if (resolved == null) {
      return AssistantRefusal(AssistantRefusalReason.notFound, text);
    }
    if (resolved.entry?.isDirectory == false) {
      return AssistantRefusal(AssistantRefusalReason.notAFolder, text);
    }
    return AssistantTaskScope(resolved.provider, resolved.path);
  }

  Future<AssistantPlan> _cleanUp() async {
    final mole = context.mole();
    if (mole == null) {
      return const AssistantRefusal(AssistantRefusalReason.noMole);
    }
    return CleanScanTask(mole);
  }

  /// The installed app the model named, found among Mole's list by its
  /// name or the name Mole accepts; a name that fits several is refused
  /// with the candidates.
  Future<AssistantPlan> _uninstallApp(Map<String, Object?> arguments) async {
    final name = arguments['name'];
    if (name is! String || name.trim().isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'name',
      );
    }
    final mole = context.mole();
    if (mole == null) {
      return const AssistantRefusal(AssistantRefusalReason.noMole);
    }
    String fold(String text) =>
        text.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    final wanted = fold(name);
    final apps = await mole.apps();
    var matches = [
      for (final app in apps)
        if (fold(app.name) == wanted || fold(app.uninstallName) == wanted) app,
    ];
    if (matches.isEmpty && wanted.isNotEmpty) {
      matches = [
        for (final app in apps)
          if (fold(app.name).contains(wanted)) app,
      ];
    }
    if (matches.isEmpty) {
      return AssistantRefusal(AssistantRefusalReason.appNotFound, name.trim());
    }
    if (matches.length > 1) {
      return AssistantRefusal(
        AssistantRefusalReason.appAmbiguous,
        matches.map((app) => app.name).join(', '),
      );
    }
    return UninstallAppProposal(
      mole,
      await mole.previewUninstall(matches.single),
    );
  }

  Future<AssistantPlan> _searchPackages(Map<String, Object?> arguments) async {
    final query = arguments['query'] ?? arguments['name'];
    if (query is! String || query.trim().isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'query',
      );
    }
    final manager = await context.packageManager();
    if (manager == null) {
      return const AssistantRefusal(AssistantRefusalReason.noPackageManager);
    }
    return PackageListInfo(manager, query.trim(), await manager.search(query));
  }

  /// The program the model named: its package id, or a name such as
  /// "VS Code" that a search narrows to one package. When the search finds
  /// several, they are shown to choose from.
  Future<AssistantPlan> _installPackage(Map<String, Object?> arguments) async {
    final name = arguments['name'] ?? arguments['id'];
    if (name is! String || name.trim().isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'name',
      );
    }
    final manager = await context.packageManager();
    if (manager == null) {
      return const AssistantRefusal(AssistantRefusalReason.noPackageManager);
    }
    final text = name.trim();
    final guess = text.toLowerCase().replaceAll(RegExp(r'\s+'), '-');
    var package = isValidPackageId(guess) ? await manager.info(guess) : null;
    if (package == null) {
      final found = await manager.search(text);
      final wanted = text.toLowerCase();
      final exact = found.where(
        (candidate) =>
            candidate.name.toLowerCase() == wanted ||
            candidate.id.toLowerCase() == wanted,
      );
      if (exact.length == 1) {
        package = exact.single;
      } else if (found.length == 1) {
        package = found.single;
      } else if (found.isEmpty) {
        return AssistantRefusal(AssistantRefusalReason.packageNotFound, text);
      } else {
        return PackageListInfo(manager, text, found);
      }
    }
    if (package.installed) {
      return AssistantRefusal(
        AssistantRefusalReason.alreadyInstalled,
        package.name,
      );
    }
    return InstallPackageProposal(manager, package);
  }

  Future<AssistantPlan> _findFiles(Map<String, Object?> arguments) async {
    final query = parseFileQuery(arguments, _now());
    if (query.isEmpty) {
      return const AssistantRefusal(AssistantRefusalReason.emptySearch);
    }
    return switch (await _scope(arguments)) {
      final AssistantRefusal refusal => refusal,
      AssistantTaskScope(:final provider, :final path) => FileSearchTask(
        provider: provider,
        root: path,
        query: query,
      ),
      _ => const AssistantRefusal(AssistantRefusalReason.missingArgument),
    };
  }

  Future<AssistantPlan> _analyzeDisk(Map<String, Object?> arguments) async =>
      switch (await _scope(arguments)) {
        final AssistantRefusal refusal => refusal,
        AssistantTaskScope(:final provider, :final path) => DiskAnalysisTask(
          provider: provider,
          root: path,
        ),
        _ => const AssistantRefusal(AssistantRefusalReason.missingArgument),
      };

  AssistantPlan _changeSetting(Map<String, Object?> arguments) {
    final settings = context.settings;
    if (settings == null) {
      return const AssistantRefusal(
        AssistantRefusalReason.unknownTool,
        AssistantTools.changeSetting,
      );
    }
    return switch (parseAssistantSetting(arguments, settings)) {
      ValidSetting(:final change) => SettingProposal(change),
      InvalidSetting(:final problem, :final detail) => AssistantRefusal(
        switch (problem) {
          SettingProblem.unknownSetting =>
            AssistantRefusalReason.unknownSetting,
          SettingProblem.invalidValue =>
            AssistantRefusalReason.invalidSettingValue,
          SettingProblem.unchanged => AssistantRefusalReason.settingUnchanged,
        },
        detail,
      ),
    };
  }

  AssistantPlan _prepareConnection(Map<String, Object?> arguments) {
    switch (parseAssistantConnection(arguments)) {
      case InvalidConnection(:final problem, :final detail):
        return AssistantRefusal(switch (problem) {
          ConnectionProblem.unknownType =>
            AssistantRefusalReason.unknownConnectionType,
          ConnectionProblem.missingAddress =>
            AssistantRefusalReason.invalidAddress,
          ConnectionProblem.invalidPort => AssistantRefusalReason.invalidPort,
        }, detail);
      case ValidConnection(:final draft):
        if (sameConnection(draft, context.connections) case final saved?) {
          return AssistantRefusal(
            AssistantRefusalReason.connectionExists,
            saved.name,
          );
        }
        return ConnectionDraftProposal(draft);
    }
  }

  AssistantPlan _runJob(Map<String, Object?> arguments) {
    final name = arguments['name'];
    if (name is! String || name.trim().isEmpty) {
      return const AssistantRefusal(
        AssistantRefusalReason.missingArgument,
        'name',
      );
    }
    final job = _findJob(name);
    if (job == null) {
      return AssistantRefusal(AssistantRefusalReason.jobNotFound, name.trim());
    }
    return RunSyncJobProposal(job);
  }

  AssistantPlan _report(Map<String, Object?> arguments) {
    final name = arguments['name'];
    if (name is! String || name.trim().isEmpty) {
      return SyncReportInfo(context.syncReports.firstOrNull);
    }
    final job = _findJob(name);
    if (job == null) {
      return AssistantRefusal(AssistantRefusalReason.jobNotFound, name.trim());
    }
    return SyncReportInfo(
      context.syncReports.where((report) => report.jobId == job.id).firstOrNull,
      jobName: job.name,
    );
  }

  /// The job with this name, or the only one whose name contains it.
  SyncJob? _findJob(String name) {
    final wanted = name.trim().toLowerCase();
    final jobs = context.syncJobs;
    final exact = jobs.where((job) => job.name.toLowerCase() == wanted);
    if (exact.isNotEmpty) return exact.first;
    final partial = jobs
        .where((job) => job.name.toLowerCase().contains(wanted))
        .toList();
    return partial.length == 1 ? partial.single : null;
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

/// Where a search or analysis looks.
class AssistantTaskScope {
  const AssistantTaskScope(this.provider, this.path);

  final StorageProvider provider;
  final String path;
}

/// Reads `find_files`' conditions: name, kind, min_size_mb, max_size_mb,
/// modified_within_days and older_than_days, against [now].
FileQuery parseFileQuery(Map<String, Object?> arguments, DateTime now) {
  String? text(String key) {
    final value = arguments[key];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  double? number(String key) {
    final value = arguments[key];
    final parsed = switch (value) {
      final num number => number.toDouble(),
      final String text => double.tryParse(text.trim().replaceAll(',', '.')),
      _ => null,
    };
    return parsed != null && parsed >= 0 ? parsed : null;
  }

  int? megabytes(String key) {
    final value = number(key);
    return value == null ? null : (value * 1024 * 1024).round();
  }

  DateTime? daysAgo(String key) {
    final value = number(key);
    return value == null
        ? null
        : now.subtract(Duration(minutes: (value * 24 * 60).round()));
  }

  final kindText = text('kind');
  final kind = kindText == null
      ? null
      : FileKind.values.where((kind) => kind.name == kindText).firstOrNull;
  var name = text('name');
  // "*" alone or "*.*" is no condition.
  if (name != null && RegExp(r'^[*.?\s]*$').hasMatch(name)) name = null;
  return FileQuery(
    name: name,
    kind: kind == FileKind.other ? null : kind,
    minBytes: megabytes('min_size_mb'),
    maxBytes: megabytes('max_size_mb'),
    modifiedAfter: daysAgo('modified_within_days'),
    modifiedBefore: daysAgo('older_than_days'),
  );
}
