import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../core/storage/providers/local_provider.dart';
import '../../core/storage/models/transfer_progress.dart';
import '../../core/storage/storage_provider.dart';
import '../file_operations/archive_service.dart';
import '../file_operations/file_operations_service.dart';
import '../file_operations/file_operations_state.dart';
import 'panel_controller.dart';
import 'panel_storage_provider.dart';

typedef PanelCommandConfirmation =
    Future<bool> Function(PanelCommandConfirmationRequest request);

class PanelCommandConfirmationRequest {
  const PanelCommandConfirmationRequest({
    required this.kind,
    required this.command,
    required this.message,
  });

  final PanelCommandConfirmationKind kind;
  final String command;
  final String message;
}

enum PanelCommandConfirmationKind { delete, shell }

class PanelCommandState {
  const PanelCommandState({
    this.history = const [],
    this.output = const [],
    this.isRunning = false,
    this.isExpanded = false,
    this.exitCode,
    this.providerName,
    this.workingDirectory,
    this.error,
  });

  final List<String> history;
  final List<String> output;
  final bool isRunning;
  final bool isExpanded;
  final int? exitCode;
  final String? providerName;
  final String? workingDirectory;
  final String? error;

  PanelCommandState copyWith({
    List<String>? history,
    List<String>? output,
    bool? isRunning,
    bool? isExpanded,
    int? exitCode,
    bool clearExitCode = false,
    String? providerName,
    String? workingDirectory,
    String? error,
    bool clearError = false,
  }) => PanelCommandState(
    history: history ?? this.history,
    output: output ?? this.output,
    isRunning: isRunning ?? this.isRunning,
    isExpanded: isExpanded ?? this.isExpanded,
    exitCode: clearExitCode ? null : (exitCode ?? this.exitCode),
    providerName: providerName ?? this.providerName,
    workingDirectory: workingDirectory ?? this.workingDirectory,
    error: clearError ? null : (error ?? this.error),
  );
}

/// Canonical command executor used by exactly one command bar per panel.
/// Every command snapshots the active tab at execution time, so changing tabs
/// while a command is visible never sends work to a stale directory.
final panelCommandProvider =
    StateNotifierProvider.family<
      PanelCommandController,
      PanelCommandState,
      PanelId
    >((ref, panelId) {
      return PanelCommandController(ref, panelId);
    });

class PanelCommandController extends StateNotifier<PanelCommandState> {
  PanelCommandController(this._ref, this.panelId)
    : super(const PanelCommandState());

  final Ref _ref;
  final PanelId panelId;
  Process? _shellProcess;
  CancelToken? _operationCancelToken;
  bool _shellCancellationRequested = false;
  static bool _shellWarningAcceptedForSession = false;

  void setExpanded(bool expanded) =>
      state = state.copyWith(isExpanded: expanded);

  void clearOutput() =>
      state = state.copyWith(output: const [], clearError: true);

  void cancel() {
    final shellProcess = _shellProcess;
    if (shellProcess != null) {
      _shellCancellationRequested = true;
      unawaited(_terminateShellProcessTree(shellProcess));
    }
    _operationCancelToken?.cancel();
    _append('İptal istendi.');
  }

  Future<void> execute(
    String source, {
    PanelCommandConfirmation? confirm,
  }) async {
    final command = source.trim();
    if (command.isEmpty || state.isRunning) return;
    final snapshot = _snapshot();
    final history = [
      ...state.history.where((item) => item != command),
      command,
    ];
    if (history.length > 100) history.removeRange(0, history.length - 100);
    state = state.copyWith(
      history: List.unmodifiable(history),
      isRunning: true,
      clearExitCode: true,
      clearError: true,
      providerName: snapshot.provider.displayName,
      workingDirectory: snapshot.path,
      isExpanded: true,
    );
    _append('\$ $command');
    _operationCancelToken = CancelToken();
    _shellCancellationRequested = false;
    try {
      if (command.startsWith('!')) {
        await _executeShell(command.substring(1).trim(), snapshot, confirm);
      } else {
        await _executeBuiltin(parse(command), snapshot, confirm);
      }
      if (_operationCancelToken?.isCancelled ?? false) {
        throw const _CommandCancelled();
      }
      state = state.copyWith(isRunning: false, exitCode: 0);
    } on _CommandCancelled {
      state = state.copyWith(isRunning: false, exitCode: 130);
      _append('İşlem kullanıcı tarafından iptal edildi.');
    } catch (error) {
      final message = error.toString();
      state = state.copyWith(isRunning: false, exitCode: 1, error: message);
      _append('Hata: $message');
    } finally {
      _shellProcess = null;
      _operationCancelToken = null;
      _shellCancellationRequested = false;
    }
  }

  _PanelCommandSnapshot _snapshot() {
    final tab = _ref.read(panelStateProvider(panelId)).activeTab;
    return _PanelCommandSnapshot(
      path: tab.currentPath,
      provider: _ref.read(panelStorageProviderProvider(panelId)),
    );
  }

  Future<void> _executeBuiltin(
    List<String> words,
    _PanelCommandSnapshot snapshot,
    PanelCommandConfirmation? confirm,
  ) async {
    if (words.isEmpty) return;
    final verb = words.first.toLowerCase();
    final args = words.skip(1).toList(growable: false);
    switch (verb) {
      case 'help':
        _append(
          'pwd | ls/dir | cd <klasör> | mkdir <ad> | touch <ad> | '
          'rm/del <yol...> | cp/copy <kaynak...> <hedef klasör> | '
          'mv/move <kaynak...> <hedef klasör> | '
          'zip <kaynak...> <arşiv.zip> | sync <hedef klasör> | clear. '
          '!komut yalnız yerel panelde çalışır.',
        );
      case 'pwd':
        _append(snapshot.path);
      case 'clear':
      case 'cls':
        clearOutput();
      case 'ls':
      case 'dir':
        final entries = await snapshot.provider.list(
          snapshot.path,
          const ListOptions(showHidden: true),
        );
        for (final entry in entries) {
          _append('${entry.isDirectory ? '[D]' : '   '} ${entry.name}');
        }
      case 'cd':
        if (args.length > 1) {
          throw ArgumentError('cd yalnız bir yol kabul eder.');
        }
        final target = args.isEmpty || args.single == '~'
            ? await snapshot.provider.homePath
            : _path(snapshot, args.single);
        final targetEntry = await snapshot.provider.stat(target);
        if (!targetEntry.isDirectory) {
          throw StateError('cd hedefi bir klasör değil: $target');
        }
        await _ref
            .read(panelControllerProvider.notifier)
            .navigate(
              panelId,
              target,
              providerId: _ref
                  .read(panelStateProvider(panelId))
                  .activeTab
                  .providerId,
            );
        state = state.copyWith(workingDirectory: target);
      case 'mkdir':
        _requireArgs(verb, args, 1);
        await _ref
            .read(fileOperationsServiceProvider.notifier)
            .mkdir(
              provider: snapshot.provider,
              parentPath: snapshot.path,
              name: args.single,
            );
        await _refresh();
      case 'touch':
        _requireArgs(verb, args, 1);
        await _ref
            .read(fileOperationsServiceProvider.notifier)
            .createFile(
              provider: snapshot.provider,
              parentPath: snapshot.path,
              name: args.single,
            );
        await _refresh();
      case 'rm':
      case 'del':
        _requireArgs(verb, args, 1);
        final accepted = await _confirm(
          confirm,
          PanelCommandConfirmationKind.delete,
          '$verb ${args.join(' ')}',
          'Seçilen öğeler geri dönüşsüz silinecek.',
        );
        if (!accepted) {
          throw const _CommandCancelled();
        }
        final entries = await Future.wait(
          args.map((arg) => snapshot.provider.stat(_path(snapshot, arg))),
        );
        await _ref
            .read(fileOperationsServiceProvider.notifier)
            .delete(
              provider: snapshot.provider,
              entries: entries,
              operationCancelToken: _operationCancelToken,
            );
        if (_operationCancelToken?.isCancelled ?? false) {
          throw const _CommandCancelled();
        }
        await _refresh();
      case 'cp':
      case 'copy':
      case 'mv':
      case 'move':
        _requireArgs(verb, args, 2);
        final entries = await Future.wait(
          args
              .sublist(0, args.length - 1)
              .map((arg) => snapshot.provider.stat(_path(snapshot, arg))),
        );
        final destination = _path(snapshot, args.last);
        final destinationEntry = await snapshot.provider.stat(destination);
        if (!destinationEntry.isDirectory) {
          throw StateError('Hedef bir klasör olmalı: $destination');
        }
        final service = _ref.read(fileOperationsServiceProvider.notifier);
        final isMove = verb == 'mv' || verb == 'move';
        final result = isMove
            ? await service.move(
                sourceProvider: snapshot.provider,
                entries: entries,
                destProvider: snapshot.provider,
                destPath: destination,
                operationCancelToken: _operationCancelToken,
              )
            : await service.copy(
                sourceProvider: snapshot.provider,
                entries: entries,
                destProvider: snapshot.provider,
                destPath: destination,
                operationCancelToken: _operationCancelToken,
              );
        if (result.state == TransferState.cancelled) {
          throw const _CommandCancelled();
        }
        if (result.state != TransferState.completed ||
            result.verification?.isSuccessful != true) {
          throw StateError(result.error ?? 'Dosya işlemi tamamlanamadı.');
        }
        await _refresh();
      case 'zip':
        _requireArgs(verb, args, 2);
        final requestedArchivePath = _path(snapshot, args.last);
        final archiveFileName = snapshot.provider.basename(
          requestedArchivePath,
        );
        final archiveName = archiveFileName.toLowerCase().endsWith('.zip')
            ? archiveFileName.substring(0, archiveFileName.length - 4)
            : archiveFileName;
        final archiveDirectory = snapshot.provider.dirname(
          requestedArchivePath,
        );
        final entries = await Future.wait(
          args
              .sublist(0, args.length - 1)
              .map((arg) => snapshot.provider.stat(_path(snapshot, arg))),
        );
        await for (final progress
            in _ref
                .read(archiveServiceProvider.notifier)
                .compress(
                  entries: entries,
                  sourceProvider: snapshot.provider,
                  destDir: archiveDirectory,
                  archiveName: archiveName,
                  format: ArchiveFormat.zip,
                  cancelToken: _operationCancelToken,
                )) {
          if (progress.error != null) throw StateError(progress.error!);
          if (progress.state == TransferState.cancelled) {
            throw const _CommandCancelled();
          }
          if (progress.state == TransferState.completed &&
              progress.verification?.isVerified != true) {
            throw StateError('ZIP doğrulaması tamamlanmadı.');
          }
        }
        await _refresh();
      case 'sync':
        _requireArgs(verb, args, 1);
        final destPath = _path(snapshot, args.single);
        final service = _ref.read(fileOperationsServiceProvider.notifier);
        final items = await service.analyzeSync(
          sourceProvider: snapshot.provider,
          sourcePath: snapshot.path,
          destProvider: snapshot.provider,
          destPath: destPath,
          operationCancelToken: _operationCancelToken,
        );
        final selected = items
            .where((item) => item.isSelected)
            .toList(growable: false);
        final result = await service.executeSync(
          sourceProvider: snapshot.provider,
          destProvider: snapshot.provider,
          destPath: destPath,
          selectedItems: selected,
          operationCancelToken: _operationCancelToken,
        );
        if (result.cancelled) throw const _CommandCancelled();
        if (result.failedFiles > 0) {
          throw StateError(result.failures.first.message);
        }
        await _refresh();
      default:
        throw ArgumentError('Bilinmeyen komut: $verb. Yardım için help yazın.');
    }
  }

  Future<void> _executeShell(
    String command,
    _PanelCommandSnapshot snapshot,
    PanelCommandConfirmation? confirm,
  ) async {
    if (command.isEmpty) {
      throw ArgumentError('! sonrasında bir komut yazın.');
    }
    if (snapshot.provider is! LocalProvider) {
      throw StateError(
        'Kabuk komutları FTP/SFTP/WebDAV/bulut panellerinde çalışmaz.',
      );
    }
    if (!Platform.isWindows && !Platform.isMacOS) {
      throw StateError(
        'Kabuk komutları yalnız Windows ve macOS sürümlerinde desteklenir.',
      );
    }
    if (!_shellWarningAcceptedForSession) {
      final accepted = await _confirm(
        confirm,
        PanelCommandConfirmationKind.shell,
        '!$command',
        'Bu komut işletim sisteminde doğrudan çalışır; uygulamanın dosya '
            'doğrulaması ve geri alma koruması uygulanmaz. Komut yerel panel '
            'klasöründeki dosyaları değiştirebilir veya silebilir.',
      );
      if (!accepted) {
        throw const _CommandCancelled();
      }
      _shellWarningAcceptedForSession = true;
    }
    final executable = Platform.isWindows ? 'powershell.exe' : '/bin/zsh';
    final arguments = Platform.isWindows
        ? ['-NoProfile', '-Command', command]
        : ['-lc', command];
    _shellProcess = await Process.start(
      executable,
      arguments,
      workingDirectory: snapshot.path,
      runInShell: false,
    );
    final process = _shellProcess!;
    final stdout = decodeShellOutput(process.stdout);
    final stderr = decodeShellOutput(process.stderr);
    final outputSubscription = stdout.listen(_append);
    final errorSubscription = stderr.listen((line) => _append('! $line'));
    final exitCode = await process.exitCode;
    await outputSubscription.cancel();
    await errorSubscription.cancel();
    if (_shellCancellationRequested ||
        (_operationCancelToken?.isCancelled ?? false)) {
      throw const _CommandCancelled();
    }
    if (exitCode != 0) {
      throw ProcessException(
        executable,
        arguments,
        'Kabuk komutu başarısız oldu.',
        exitCode,
      );
    }
    await _refresh();
  }

  /// Decodes shell output without allowing one malformed byte to turn a
  /// completed command into a controller error (notably on Windows code pages).
  static Stream<String> decodeShellOutput(Stream<List<int>> stream) => stream
      .transform(const Utf8Decoder(allowMalformed: true))
      .transform(const LineSplitter());

  /// Terminates only descendants of [process] and then its shell host.
  ///
  /// Windows owns this operation through taskkill's /T option. macOS obtains
  /// the current descendant graph from `ps` and signals leaves before their
  /// parent; it never signals a process group, which could include the app.
  static Future<void> _terminateShellProcessTree(Process process) async {
    try {
      if (Platform.isWindows) {
        await Process.run('taskkill.exe', [
          '/PID',
          '${process.pid}',
          '/T',
          '/F',
        ], runInShell: false);
        return;
      }
      if (Platform.isMacOS) {
        final listing = await Process.run('/bin/ps', [
          '-axo',
          'pid=,ppid=',
        ], runInShell: false);
        final parents = <int, int>{};
        for (final line in (listing.stdout as String).split('\n')) {
          final fields = line.trim().split(RegExp(r'\s+'));
          if (fields.length != 2) continue;
          final pid = int.tryParse(fields[0]);
          final parentPid = int.tryParse(fields[1]);
          if (pid != null && parentPid != null) parents[pid] = parentPid;
        }
        final descendants = <int>[];
        var pendingParents = <int>{process.pid};
        while (pendingParents.isNotEmpty) {
          final children = parents.entries
              .where((entry) => pendingParents.contains(entry.value))
              .map((entry) => entry.key)
              .toSet();
          descendants.addAll(children);
          pendingParents = children;
        }
        final targets = [...descendants.reversed, process.pid];
        await Process.run('/bin/kill', [
          '-TERM',
          ...targets.map((pid) => '$pid'),
        ], runInShell: false);
        return;
      }
    } catch (_) {
      // A process can exit between cancellation and tree collection.
    }
    process.kill(ProcessSignal.sigterm);
  }

  Future<bool> _confirm(
    PanelCommandConfirmation? callback,
    PanelCommandConfirmationKind kind,
    String command,
    String message,
  ) async {
    if (callback == null) return false;
    return callback(
      PanelCommandConfirmationRequest(
        kind: kind,
        command: command,
        message: message,
      ),
    );
  }

  String _path(_PanelCommandSnapshot snapshot, String input) {
    if (input.startsWith('/') || RegExp(r'^[A-Za-z]:[\\/]').hasMatch(input)) {
      return snapshot.provider.normalizePath(input);
    }
    return snapshot.provider.normalizePath(
      snapshot.provider.joinPath(snapshot.path, input),
    );
  }

  Future<void> _refresh() =>
      _ref.read(panelControllerProvider.notifier).refresh(panelId);

  void _append(String line) {
    final next = [...state.output, line];
    if (next.length > 500) next.removeRange(0, next.length - 500);
    state = state.copyWith(output: List.unmodifiable(next));
  }

  void _requireArgs(String command, List<String> args, int count) {
    if (args.length < count) {
      throw ArgumentError('$command için en az $count argüman gerekli.');
    }
  }

  static List<String> parse(String input) {
    final words = <String>[];
    final buffer = StringBuffer();
    String? quote;
    for (var index = 0; index < input.length; index++) {
      final char = input[index];
      if (char == '\\' && index + 1 < input.length) {
        final next = input[index + 1];
        if (quote != null && (next == quote || next == '\\')) {
          buffer.write(next);
          index++;
          continue;
        }
        buffer.write(char);
        continue;
      }
      if ((char == '"' || char == "'") && (quote == null || quote == char)) {
        quote = quote == null ? char : null;
        continue;
      }
      if (char.trim().isEmpty && quote == null) {
        if (buffer.isNotEmpty) {
          words.add(buffer.toString());
          buffer.clear();
        }
        continue;
      }
      buffer.write(char);
    }
    if (quote != null) {
      throw const FormatException('Kapanmamış tırnak işareti.');
    }
    if (buffer.isNotEmpty) {
      words.add(buffer.toString());
    }
    return words;
  }
}

class _PanelCommandSnapshot {
  const _PanelCommandSnapshot({required this.path, required this.provider});
  final String path;
  final StorageProvider provider;
}

class _CommandCancelled implements Exception {
  const _CommandCancelled();
}
