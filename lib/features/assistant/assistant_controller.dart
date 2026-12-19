import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_backend.dart';
import '../../core/ai/ai_exception.dart';
import '../../core/ai/ai_models.dart';
import '../../core/ai/ai_permissions.dart';
import '../../core/ai/internet_backend.dart';
import '../../core/platform/mole.dart';
import '../../core/platform/package_manager.dart';
import '../../core/settings/settings_provider.dart';
import '../../core/storage/models/connection_profile.dart';
import '../../core/storage/models/transfer_progress.dart';
import '../../core/storage/storage_provider.dart';
import '../../core/storage/storage_provider_service.dart';
import '../connections/connection_repository.dart';
import '../connections/network_scanner.dart';
import '../file_operations/file_operations_service.dart';
import '../file_operations/file_operations_state.dart';
import '../file_operations/sync_job_models.dart';
import '../file_operations/sync_repositories.dart';
import '../shell_adaptive/panel_controller.dart';
import '../shell_adaptive/panel_storage_provider.dart';
import 'assistant_context.dart';
import 'assistant_error_report.dart';
import 'assistant_executor.dart';
import 'assistant_file_search.dart';
import 'assistant_planner.dart';
import 'assistant_settings.dart';
import 'assistant_sync_jobs.dart';
import 'assistant_tools.dart';

/// One entry of the assistant conversation.
sealed class AssistantItem {
  const AssistantItem(this.id);

  final int id;
}

enum AssistantUserKind { question, explain }

class AssistantUserItem extends AssistantItem {
  const AssistantUserItem(
    super.id,
    this.text, {
    this.kind = AssistantUserKind.question,
  });

  final String text;

  /// An explanation request shows the error rather than a question.
  final AssistantUserKind kind;
}

class AssistantReplyItem extends AssistantItem {
  const AssistantReplyItem(super.id, this.text);

  final String text;
}

class AssistantRefusalItem extends AssistantItem {
  const AssistantRefusalItem(super.id, this.refusal);

  final AssistantRefusal refusal;
}

/// The saved jobs, as the model asked to show them.
class AssistantJobListItem extends AssistantItem {
  const AssistantJobListItem(super.id, this.jobs);

  final List<SyncJob> jobs;
}

/// The saved connections, as the model asked to show them.
class AssistantConnectionListItem extends AssistantItem {
  const AssistantConnectionListItem(super.id, this.connections);

  final List<ConnectionProfile> connections;
}

/// The file servers a network scan found.
class AssistantScanResultItem extends AssistantItem {
  const AssistantScanResultItem(super.id, this.services);

  final List<DiscoveredService> services;
}

/// A saved job's run report.
class AssistantReportItem extends AssistantItem {
  const AssistantReportItem(super.id, this.report, {this.jobName});

  /// Null when the job has not run yet.
  final SyncRunReport? report;
  final String? jobName;
}

class AssistantErrorItem extends AssistantItem {
  const AssistantErrorItem(super.id, this.code);

  final AiErrorCode code;
}

enum PermissionAnswer { once, always, no }

/// Asks whether a model on the internet may act on this computer, before
/// the question that needs it is sent.
class AssistantPermissionItem extends AssistantItem {
  const AssistantPermissionItem(super.id, this.source, {this.answer});

  final InternetSource source;

  /// Null while it waits.
  final PermissionAnswer? answer;
}

enum ProposalStatus { pending, running, done, failed, declined }

class AssistantProposalItem extends AssistantItem {
  const AssistantProposalItem(
    super.id,
    this.proposal, {
    this.status = ProposalStatus.pending,
    this.error,
    this.output = const [],
  });

  final AssistantProposal proposal;
  final ProposalStatus status;

  /// Why the operation failed, when it did.
  final String? error;

  /// The last lines an installer printed.
  final List<String> output;

  AssistantProposalItem copyWith({
    ProposalStatus? status,
    String? error,
    List<String>? output,
  }) => AssistantProposalItem(
    id,
    proposal,
    status: status ?? this.status,
    error: error ?? this.error,
    output: output ?? this.output,
  );
}

enum TaskStatus { running, done, cancelled, failed }

/// Programs found for a search, each with a way to install it.
class AssistantPackageListItem extends AssistantItem {
  const AssistantPackageListItem(super.id, this.info);

  final PackageListInfo info;
}

/// A search or disk analysis: running with its progress, then its result.
class AssistantTaskItem extends AssistantItem {
  const AssistantTaskItem(
    super.id,
    this.task, {
    this.status = TaskStatus.running,
    this.progress,
    this.search,
    this.analysis,
    this.error,
  });

  final FolderTask task;
  final TaskStatus status;
  final ScanProgress? progress;
  final FileSearchResult? search;
  final DiskAnalysis? analysis;
  final String? error;

  AssistantTaskItem copyWith({
    TaskStatus? status,
    ScanProgress? progress,
    FileSearchResult? search,
    DiskAnalysis? analysis,
    String? error,
  }) => AssistantTaskItem(
    id,
    task,
    status: status ?? this.status,
    progress: progress ?? this.progress,
    search: search ?? this.search,
    analysis: analysis ?? this.analysis,
    error: error ?? this.error,
  );
}

/// Mole looking for what a cleanup would remove, then what it found.
class AssistantCleanScanItem extends AssistantItem {
  const AssistantCleanScanItem(
    super.id,
    this.task, {
    this.status = TaskStatus.running,
    this.line,
    this.preview,
    this.error,
  });

  final CleanScanTask task;
  final TaskStatus status;

  /// Mole's latest output line while it looks.
  final String? line;
  final CleanPreview? preview;
  final String? error;

  AssistantCleanScanItem copyWith({
    TaskStatus? status,
    String? line,
    CleanPreview? preview,
    String? error,
  }) => AssistantCleanScanItem(
    id,
    task,
    status: status ?? this.status,
    line: line ?? this.line,
    preview: preview ?? this.preview,
    error: error ?? this.error,
  );
}

@immutable
class AssistantState {
  const AssistantState({
    this.items = const [],
    this.busy = false,
    this.open = false,
    this.draft,
  });

  final List<AssistantItem> items;

  /// True while the model is thinking.
  final bool busy;

  /// Whether the panel is shown.
  final bool open;

  /// Text to put in the question field for the user to finish and send.
  final String? draft;

  AssistantState copyWith({
    List<AssistantItem>? items,
    bool? busy,
    bool? open,
    String? draft,
    bool clearDraft = false,
  }) => AssistantState(
    items: items ?? this.items,
    busy: busy ?? this.busy,
    open: open ?? this.open,
    draft: clearDraft ? null : draft ?? this.draft,
  );
}

/// Where the user is: the active panel, the other one and this computer.
/// Tests replace it; the app reads the panels.
final assistantContextProvider = Provider<Future<AssistantContext> Function()>((
  ref,
) {
  return () async {
    final jobs = ref.read(syncJobRepositoryProvider.notifier);
    final history = ref.read(syncHistoryRepositoryProvider.notifier);
    final connections = ref.read(connectionRepositoryProvider.notifier);
    await jobs.loaded;
    await history.loaded;
    await connections.loaded;
    final reports = [...ref.read(syncHistoryRepositoryProvider)]
      ..sort((a, b) => b.completedAt.compareTo(a.completedAt));
    final activeId = ref.read(activePanelProvider);
    final otherId = activeId == PanelId.a ? PanelId.b : PanelId.a;
    AssistantPanel? panel(PanelId id) {
      final StorageProvider provider;
      try {
        provider = ref.read(panelStorageProviderProvider(id));
      } on StateError {
        // A panel whose connection dropped offers no paths.
        return null;
      }
      return AssistantPanel(
        provider: provider,
        path: ref.read(panelStateProvider(id)).activeTab.currentPath,
      );
    }

    return AssistantContext(
      active:
          panel(activeId) ??
          AssistantPanel(
            provider: ref.read(localStorageProviderProvider),
            path: ref.read(panelStateProvider(activeId)).activeTab.currentPath,
          ),
      other: panel(otherId),
      numbered: [
        for (final id in ref.read(panelWorkspaceProvider).panelOrder) panel(id),
      ],
      local: ref.read(localStorageProviderProvider),
      syncJobs: ref.read(syncJobRepositoryProvider),
      syncReports: reports,
      connections: ref.read(connectionRepositoryProvider),
      settings: ref.read(settingsProvider),
      packageManager: ref.read(assistantPackageManagerProvider),
      mole: ref.read(assistantMoleProvider),
    );
  };
});

/// Scans the local network for file servers. Tests replace it.
final assistantNetworkScanProvider =
    Provider<Future<List<DiscoveredService>> Function()>(
      (ref) => ref.read(networkScannerProvider.notifier).scanNetwork,
    );

/// This computer's package manager, looked up once. Tests replace it.
final assistantPackageManagerProvider =
    Provider<Future<PackageManager?> Function()>((ref) {
      Future<PackageManager?>? found;
      return () => found ??= findPackageManager();
    });

/// Mole, when installed. Tests replace it.
final assistantMoleProvider = Provider<Mole? Function()>((ref) => findMole);

/// Searches and measures folders. Tests replace it.
final assistantFileSearchProvider = Provider<FileSearch>(
  (ref) => const FileSearch(),
);

/// Opens [folder] of [provider] in the active panel. Tests replace it.
final assistantRevealProvider =
    Provider<Future<void> Function(StorageProvider provider, String folder)>(
      (ref) =>
          (provider, folder) => ref
              .read(panelControllerProvider.notifier)
              .navigate(
                ref.read(activePanelProvider),
                folder,
                providerId: provider.profile?.id ?? 'local',
              ),
    );

/// Shows the result of an operation in the panels. Tests replace it.
final assistantRefreshPanelsProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    final panels = ref.read(panelControllerProvider.notifier);
    for (final id in [PanelId.a, PanelId.b]) {
      await panels.refresh(id);
    }
  };
});

/// The model's answer as plain text: markdown emphasis and headings are
/// dropped, list markers become bullets.
String plainModelText(String text) => text
    .replaceAll('**', '')
    .replaceAll('__', '')
    .replaceAllMapped(RegExp(r'^#{1,6}\s+', multiLine: true), (_) => '')
    .replaceAllMapped(
      RegExp(r'^(\s*)[*-]\s+', multiLine: true),
      (m) => '${m[1]}• ',
    )
    .trim();

/// A question that waits for the user's answer on a permission card.
typedef _Waiting = ({
  int card,
  InternetSource source,
  List<AiMessage> history,
  String question,
  String system,
  List<AiToolSpec> tools,
});

/// The assistant conversation: questions go to the chosen model, tool calls
/// become proposals, and approved proposals run through the operation
/// engine. Nothing runs without the user's approval, and a model on the
/// internet needs a permission before it can propose or look up anything.
class AssistantController extends Notifier<AssistantState> {
  var _nextId = 0;

  /// How many earlier questions and answers the model sees.
  static const historyTurns = 6;

  @override
  AssistantState build() {
    // A scan of a service that lost its permission stops.
    // Weak: without a model on the internet nothing reads the permissions.
    ref.listen(aiPermissionsProvider, weak: true, (_, _) {
      for (final MapEntry(key: id, value: token) in _tasks.entries) {
        if (!_mayRun(id)) token.cancel();
      }
    });
    return const AssistantState();
  }

  _Waiting? _waiting;

  /// The services the user said no to, until the conversation is cleared.
  final Set<String> _chatOnly = {};

  /// Why an item of a model on the internet may run; an item of a model on
  /// this computer has no entry.
  final Map<int, ActionGrant> _grants = {};

  bool _mayRun(int id) {
    final grant = _grants[id];
    return grant == null ||
        ref.read(aiPermissionsProvider.notifier).allows(grant);
  }

  /// Whether card [id] may still run. A card whose service lost its
  /// permission is closed and the reason shown.
  bool checkPermission(int id) {
    if (_mayRun(id)) return true;
    decline(id);
    _add(AssistantErrorItem(_nextId++, AiErrorCode.actionsNotAllowed));
    return false;
  }

  void toggle() => state = state.copyWith(open: !state.open);

  void close() => state = state.copyWith(open: false);

  void clear() {
    stopAsking();
    stopAllTasks();
    _waiting = null;
    _chatOnly.clear();
    _grants.clear();
    state = state.copyWith(items: const []);
  }

  /// Counts questions; an answer to an older (stopped) one is dropped.
  var _question = 0;

  /// Stops the question the model is working on. Whatever it still answers
  /// is thrown away, and a new question can be asked at once.
  void stopAsking() {
    if (!state.busy) return;
    _question++;
    ref.read(aiBackendProvider).cancel();
    _add(AssistantErrorItem(_nextId++, AiErrorCode.cancelled));
    state = state.copyWith(busy: false);
  }

  final Map<int, CancelToken> _tasks = {};

  /// Stops search or analysis [id]; what it found so far is kept.
  void stopTask(int id) => _tasks[id]?.cancel();

  void stopAllTasks() {
    for (final token in _tasks.values) {
      token.cancel();
    }
  }

  Future<void> _runTask(AssistantTaskItem item) async {
    final cancel = CancelToken();
    _tasks[item.id] = cancel;
    final search = ref.read(assistantFileSearchProvider);
    var current = item;
    void update(AssistantTaskItem next) {
      current = next;
      // The item may have been cleared away meanwhile.
      if (state.items.any((existing) => existing.id == next.id)) {
        _replace(next);
      }
    }

    void progress(ScanProgress progress) {
      if (current.status == TaskStatus.running) {
        update(current.copyWith(progress: progress));
      }
    }

    try {
      switch (item.task) {
        case FileSearchTask(:final provider, :final root, :final query):
          final result = await search.search(
            provider,
            root,
            query,
            cancel: cancel,
            onProgress: progress,
          );
          update(
            current.copyWith(
              status: result.gaps.cancelled
                  ? TaskStatus.cancelled
                  : TaskStatus.done,
              search: result,
            ),
          );
        case DiskAnalysisTask(:final provider, :final root):
          final result = await search.analyze(
            provider,
            root,
            cancel: cancel,
            onProgress: progress,
          );
          update(
            current.copyWith(
              status: result.gaps.cancelled
                  ? TaskStatus.cancelled
                  : TaskStatus.done,
              analysis: result,
            ),
          );
      }
    } on StorageException catch (error) {
      debugPrint('ASSISTANT TASK FAILED: ${error.code}: ${error.message}');
      update(
        current.copyWith(
          status: TaskStatus.failed,
          error: redactSecrets(error.message),
        ),
      );
    } finally {
      _tasks.remove(item.id);
    }
  }

  Future<void> send(String text) async {
    final question = redactSecrets(text.trim());
    if (question.isEmpty || state.busy) return;
    if (AssistantTools.knownLimit(question) case final reason?) {
      _add(AssistantUserItem(_nextId++, question));
      _add(AssistantRefusalItem(_nextId++, AssistantRefusal(reason)));
      return;
    }
    await _ask(
      shown: question,
      question: question,
      system: AssistantTools.systemPromptFor(DateTime.now()),
      tools: AssistantTools.forQuestion(question),
    );
  }

  /// Opens the panel and asks the model what went wrong in [report]. The
  /// model gets no tools here: an explanation never starts an operation.
  Future<void> explain(AssistantErrorReport report) async {
    if (!state.open) state = state.copyWith(open: true);
    if (state.busy) return;
    await _ask(
      shown: redactSecrets(report.message),
      question: report.toPrompt(),
      system: AssistantTools.explainPrompt,
      tools: const [],
      kind: AssistantUserKind.explain,
    );
  }

  Future<void> _ask({
    required String shown,
    required String question,
    required String system,
    required List<AiToolSpec> tools,
    AssistantUserKind kind = AssistantUserKind.question,
  }) async {
    // A new question instead of an answer on the card.
    if (_waiting case final waiting?) _closeCard(waiting, PermissionAnswer.no);
    final history = _history();
    _add(AssistantUserItem(_nextId++, shown, kind: kind));
    await _run(
      history: history,
      question: question,
      system: system,
      tools: tools,
    );
  }

  void _closeCard(_Waiting waiting, PermissionAnswer answer) {
    _waiting = null;
    _replace(
      AssistantPermissionItem(waiting.card, waiting.source, answer: answer),
    );
  }

  /// The user answered permission card [id]; the question goes on.
  Future<void> answerPermission(int id, PermissionAnswer answer) async {
    final waiting = _waiting;
    if (waiting == null || waiting.card != id || state.busy) return;
    _closeCard(waiting, answer);
    final permissions = ref.read(aiPermissionsProvider.notifier);
    final scope = waiting.source.scope;
    ActionGrant? once;
    switch (answer) {
      case PermissionAnswer.once:
        once = permissions.allowOnce(scope);
      case PermissionAnswer.always:
        await permissions.setActions(scope, allowed: true);
      case PermissionAnswer.no:
        _chatOnly.add(scope);
    }
    await _run(
      history: waiting.history,
      question: waiting.question,
      system: waiting.system,
      tools: waiting.tools,
      once: once,
    );
  }

  /// What the chosen model on the internet may do for a question; null for
  /// a model on this computer.
  Future<({InternetSource source, ActionGrant? grant, bool ask})?> _access({
    required bool needsTools,
    ActionGrant? once,
  }) async {
    final choice = ref.read(settingsProvider).aiModel;
    if (choice == null || !choice.runsOnInternet) return null;
    await ref.read(aiPermissionsProvider.future);
    final source = await ref.read(internetSourceProvider.future);
    if (ref.read(settingsProvider).aiModel != choice) {
      throw const AiException(AiErrorCode.cancelled, 'the model was changed');
    }
    if (source == null) {
      throw const AiException(
        AiErrorCode.modelRemoved,
        'the service was deleted',
      );
    }
    final permissions = ref.read(aiPermissionsProvider.notifier);
    if (!permissions.allowsData(source.scope)) {
      throw const AiException(
        AiErrorCode.dataNotAllowed,
        'sending data to this service is not allowed',
      );
    }
    if (!needsTools || !source.canUseTools) {
      return (source: source, grant: null, ask: false);
    }
    final grant = once != null && once.scope == source.scope
        ? once
        : ActionGrant(source.scope);
    if (permissions.allows(grant)) {
      return (source: source, grant: grant, ask: false);
    }
    return (
      source: source,
      grant: null,
      ask: !_chatOnly.contains(source.scope),
    );
  }

  Future<void> _run({
    required List<AiMessage> history,
    required String question,
    required String system,
    required List<AiToolSpec> tools,
    ActionGrant? once,
  }) async {
    state = state.copyWith(busy: true);
    final asked = ++_question;
    bool stopped() => asked != _question;
    try {
      final access = await _access(needsTools: tools.isNotEmpty, once: once);
      if (stopped()) return;
      if (access != null && access.ask) {
        final card = _nextId++;
        _waiting = (
          card: card,
          source: access.source,
          history: history,
          question: question,
          system: system,
          tools: tools,
        );
        _add(AssistantPermissionItem(card, access.source));
        return;
      }
      // The model asked now gets the whole answer; another one chosen
      // meanwhile must not get this one's permission.
      final backend = ref.read(aiBackendProvider);
      final grant = access?.grant;
      bool allowed() =>
          access == null ||
          (grant != null &&
              ref.read(aiPermissionsProvider.notifier).allows(grant));
      final offered = allowed() ? tools : const <AiToolSpec>[];
      final messages = [
        AiMessage.system(
          tools.isNotEmpty && offered.isEmpty
              ? AssistantTools.chatOnlyPrompt
              : system,
        ),
        ...history,
        AiMessage.user(question),
      ];
      final planner = AssistantPlanner(
        await ref.read(assistantContextProvider)(),
      );
      final shownInfo = <String>{};
      for (var round = 0; ; round++) {
        final reply = await backend.chat(messages, tools: offered);
        if (stopped()) return;
        // Planning a call already looks around on this computer.
        if (reply.toolCalls.isNotEmpty && !allowed()) {
          _add(AssistantErrorItem(_nextId++, AiErrorCode.actionsNotAllowed));
          break;
        }
        // Without tools offered (an explanation) no call becomes a proposal.
        final calls = tools.isEmpty ? const <AiToolCall>[] : reply.toolCalls;
        final plans = [for (final call in calls) await planner.plan(call)];
        if (stopped()) return;
        if (plans.isNotEmpty && !allowed()) {
          _add(AssistantErrorItem(_nextId++, AiErrorCode.actionsNotAllowed));
          break;
        }
        for (final (index, plan) in plans.indexed) {
          // A list the model asks for again is already on screen.
          if (plan is AssistantInfo && !shownInfo.add(calls[index].name)) {
            continue;
          }
          _showPlan(plan);
          if (grant != null) _grants[state.items.last.id] = grant;
        }
        // A model that only looked something up (often before doing what
        // was asked) gets the answer and one more turn.
        if (round < readRounds &&
            plans.isNotEmpty &&
            plans.every((plan) => plan is AssistantInfo)) {
          messages
            ..add(
              AiMessage(
                role: AiRole.assistant,
                content: reply.text,
                toolCalls: calls,
                native: reply.native,
              ),
            )
            ..addAll([
              for (final (index, plan) in plans.indexed)
                AiMessage.toolResult(
                  calls[index].id,
                  describeInfoForModel(plan as AssistantInfo),
                ),
            ]);
          continue;
        }
        final answer = plainModelText(reply.text);
        if (answer.isNotEmpty) {
          _add(AssistantReplyItem(_nextId++, answer));
        } else if (plans.isEmpty && shownInfo.isEmpty) {
          // Nothing else tells the user that the model is done.
          _add(AssistantErrorItem(_nextId++, AiErrorCode.emptyAnswer));
        }
        break;
      }
    } on AiException catch (error) {
      if (stopped()) return;
      debugPrint('ASSISTANT FAILED: ${error.code.name}: ${error.message}');
      _add(AssistantErrorItem(_nextId++, error.code));
    } on StorageException catch (error) {
      if (stopped()) return;
      debugPrint('ASSISTANT PLAN FAILED: ${error.code}: ${error.message}');
      _add(AssistantErrorItem(_nextId++, AiErrorCode.serverError));
    } finally {
      if (!stopped()) state = state.copyWith(busy: false);
    }
  }

  /// How many times the model may look something up before answering.
  static const readRounds = 1;

  void _showPlan(AssistantPlan plan) => _add(switch (plan) {
    FolderTask() => _startTask(plan),
    CleanScanTask() => _startCleanScan(plan),
    PackageListInfo() => AssistantPackageListItem(_nextId++, plan),
    AssistantProposal() => AssistantProposalItem(_nextId++, plan),
    AssistantRefusal() => AssistantRefusalItem(_nextId++, plan),
    SyncJobListInfo(:final jobs) => AssistantJobListItem(_nextId++, jobs),
    ConnectionListInfo(:final connections) => AssistantConnectionListItem(
      _nextId++,
      connections,
    ),
    SyncReportInfo(:final report, :final jobName) => AssistantReportItem(
      _nextId++,
      report,
      jobName: jobName,
    ),
  });

  /// Runs proposal [id] after the user approved it.
  Future<void> approve(int id) async {
    final item = _proposal(id);
    if (item == null || item.status != ProposalStatus.pending) return;
    // A connection draft is approved in the connection form, where the
    // user also types the password; see [connectionFormClosed].
    if (item.proposal is ConnectionDraftProposal) return;
    if (!checkPermission(id)) return;
    _replace(item.copyWith(status: ProposalStatus.running));
    switch (item.proposal) {
      case final FileOperationProposal proposal:
        await _runFileOperation(item, proposal);
        await ref.read(assistantRefreshPanelsProvider)();
      case final SyncJobProposal proposal:
        await _runSyncJob(item, proposal);
      case ScanNetworkProposal():
        await _scanNetwork(item);
      case final InstallPackageProposal proposal:
        await _runWithOutput(
          item,
          (onLine) =>
              proposal.manager.install(proposal.package, onLine: onLine),
          // Trust what is on the computer, not the installer's exit code.
          check: () async =>
              (await proposal.manager.info(proposal.package.id))?.installed ??
              true,
          failure: proposal.package.id,
        );
      case CleanProposal(:final mole):
        await _runWithOutput(item, (onLine) => mole.clean(onLine: onLine));
      case UninstallAppProposal(:final mole, :final preview):
        await _runWithOutput(
          item,
          (onLine) => mole.uninstall(preview.app, onLine: onLine),
          check: () async =>
              FileSystemEntity.typeSync(preview.app.path) ==
              FileSystemEntityType.notFound,
          failure: preview.app.name,
        );
      case SettingProposal(:final change):
        await ref.read(assistantSettingsWriterProvider)(change);
        _replace(item.copyWith(status: ProposalStatus.done));
      case ConnectionDraftProposal():
        break;
    }
  }

  Future<void> _scanNetwork(AssistantProposalItem item) async {
    try {
      final services = await ref.read(assistantNetworkScanProvider)();
      _replace(item.copyWith(status: ProposalStatus.done));
      _add(AssistantScanResultItem(_nextId++, services));
    } on SocketException catch (error) {
      debugPrint('ASSISTANT SCAN FAILED: ${error.message}');
      _replace(
        item.copyWith(status: ProposalStatus.failed, error: error.message),
      );
    }
  }

  static const _shownOutput = 8;

  /// Runs an approved program (an installer, Mole) and shows its last
  /// output lines on the card; [check] then looks whether it did its job.
  Future<void> _runWithOutput(
    AssistantProposalItem item,
    Future<void> Function(void Function(String line) onLine) run, {
    Future<bool> Function()? check,
    String? failure,
  }) async {
    var current = item;
    final lines = <String>[];
    void show(AssistantProposalItem next) {
      current = next;
      if (state.items.any((existing) => existing.id == next.id)) {
        _replace(next);
      }
    }

    try {
      await run((line) {
        final text = redactSecrets(line.trimRight());
        if (text.trim().isEmpty) return;
        lines.add(text);
        if (lines.length > _shownOutput) lines.removeAt(0);
        show(current.copyWith(output: List.unmodifiable(lines)));
      });
      final ok = check == null || await check();
      show(
        current.copyWith(
          status: ok ? ProposalStatus.done : ProposalStatus.failed,
          error: ok ? null : failure,
        ),
      );
    } on PackageManagerException catch (error) {
      debugPrint('ASSISTANT RUN FAILED: $error');
      show(
        current.copyWith(
          status: ProposalStatus.failed,
          error: lines.isEmpty ? error.message : lines.last,
        ),
      );
    } on MoleException catch (error) {
      debugPrint('ASSISTANT RUN FAILED: $error');
      show(
        current.copyWith(
          status: ProposalStatus.failed,
          error: lines.isEmpty ? error.message : lines.last,
        ),
      );
    } on ProcessException catch (error) {
      debugPrint('ASSISTANT RUN FAILED: ${error.message}');
      show(
        current.copyWith(status: ProposalStatus.failed, error: error.message),
      );
    }
  }

  /// Offers to install [package], chosen from the search result [from].
  void proposeInstall(
    PackageManager manager,
    PackageInfo package, {
    required int from,
  }) {
    if (!checkPermission(from)) return;
    if (package.installed) {
      _add(
        AssistantRefusalItem(
          _nextId++,
          AssistantRefusal(
            AssistantRefusalReason.alreadyInstalled,
            package.name,
          ),
        ),
      );
      return;
    }
    _add(
      AssistantProposalItem(
        _nextId++,
        InstallPackageProposal(manager, package),
      ),
    );
    _keepGrant(from);
  }

  /// The connection form opened from proposal [id] was closed; [saved] is
  /// whether the user saved the connection.
  void connectionFormClosed(int id, {required bool saved}) {
    final item = _proposal(id);
    if (item == null || item.status != ProposalStatus.pending) return;
    _replace(
      item.copyWith(
        status: saved ? ProposalStatus.done : ProposalStatus.declined,
      ),
    );
  }

  Future<void> _runFileOperation(
    AssistantProposalItem item,
    FileOperationProposal proposal,
  ) async {
    final executor = AssistantExecutor(
      ref.read(fileOperationsServiceProvider.notifier),
    );
    try {
      final result = await executor.run(proposal);
      final failed = result != null && result.state != TransferState.completed;
      _replace(
        item.copyWith(
          status: failed ? ProposalStatus.failed : ProposalStatus.done,
          error: failed ? (result.error ?? result.state.name) : null,
        ),
      );
    } on StorageException catch (error) {
      _replace(
        item.copyWith(status: ProposalStatus.failed, error: error.message),
      );
    } on Exception catch (error) {
      // The archive engine reports an unreadable or locked archive this way.
      debugPrint('ASSISTANT FILE OPERATION FAILED: $error');
      _replace(
        item.copyWith(
          status: ProposalStatus.failed,
          error: redactSecrets(
            error.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
    }
  }

  Future<void> _runSyncJob(
    AssistantProposalItem item,
    SyncJobProposal proposal,
  ) async {
    final jobs = ref.read(assistantSyncJobsProvider);
    try {
      switch (proposal) {
        case SaveSyncJobProposal():
          await jobs.save(
            name: proposal.name,
            sourceProvider: proposal.sourceProvider,
            sourcePath: proposal.sourcePath,
            destinationProvider: proposal.destinationProvider,
            destinationPath: proposal.destinationPath,
            schedule: proposal.schedule,
          );
          _replace(item.copyWith(status: ProposalStatus.done));
        case RunSyncJobProposal(:final job):
          final report = await jobs.run(job);
          final ok = report.outcome == SyncRunOutcome.success;
          _replace(
            item.copyWith(
              status: ok ? ProposalStatus.done : ProposalStatus.failed,
              error: ok ? null : report.outcome.name,
            ),
          );
          _add(AssistantReportItem(_nextId++, report, jobName: job.name));
      }
    } on Exception catch (error) {
      // Name taken meanwhile, schedule refused by the system, job already
      // running, destination busy: the card says what happened.
      debugPrint('ASSISTANT JOB FAILED: $error');
      _replace(
        item.copyWith(
          status: ProposalStatus.failed,
          error: redactSecrets(error.toString()),
        ),
      );
    } on StateError catch (error) {
      debugPrint('ASSISTANT JOB FAILED: $error');
      _replace(
        item.copyWith(
          status: ProposalStatus.failed,
          error: redactSecrets(error.message),
        ),
      );
    }
  }

  /// Puts [text] in the question field, for the user to finish and send.
  void suggest(String text) => state = state.copyWith(draft: text, open: true);

  /// The question field took the draft.
  void draftTaken() => state = state.copyWith(clearDraft: true);

  void decline(int id) {
    final item = _proposal(id);
    if (item == null || item.status != ProposalStatus.pending) return;
    _replace(item.copyWith(status: ProposalStatus.declined));
  }

  /// The last questions and text answers, for follow-up questions.
  List<AiMessage> _history() {
    final messages = <AiMessage?>[
      for (final item in state.items)
        switch (item) {
          AssistantUserItem(:final text) => AiMessage.user(text),
          AssistantReplyItem(:final text) => AiMessage(
            role: AiRole.assistant,
            content: text,
          ),
          _ => null,
        },
    ].nonNulls.toList();
    const keep = historyTurns * 2;
    return messages.length > keep
        ? messages.sublist(messages.length - keep)
        : messages;
  }

  AssistantCleanScanItem _startCleanScan(CleanScanTask task) {
    final item = AssistantCleanScanItem(_nextId++, task);
    scheduleMicrotask(() => unawaited(_runCleanScan(item)));
    return item;
  }

  /// Runs Mole's preview; when it found something, the cleanup itself is
  /// offered on an approval card below it.
  Future<void> _runCleanScan(AssistantCleanScanItem item) async {
    final cancel = CancelToken();
    _tasks[item.id] = cancel;
    var current = item;
    void update(AssistantCleanScanItem next) {
      current = next;
      if (state.items.any((existing) => existing.id == next.id)) {
        _replace(next);
      }
    }

    try {
      final preview = await item.task.mole.previewClean(
        cancel: cancel,
        onLine: (line) {
          final text = line.trim();
          if (text.isNotEmpty && current.status == TaskStatus.running) {
            update(current.copyWith(line: redactSecrets(text)));
          }
        },
      );
      update(current.copyWith(status: TaskStatus.done, preview: preview));
      if (preview.items.isNotEmpty &&
          state.items.any((existing) => existing.id == item.id)) {
        _add(
          AssistantProposalItem(
            _nextId++,
            CleanProposal(item.task.mole, preview),
          ),
        );
        _keepGrant(item.id);
      }
    } on MoleException catch (error) {
      if (cancel.isCancelled) {
        update(current.copyWith(status: TaskStatus.cancelled));
      } else {
        debugPrint('ASSISTANT CLEAN SCAN FAILED: ${error.message}');
        update(
          current.copyWith(
            status: TaskStatus.failed,
            error: redactSecrets(
              error.lines.lastWhere(
                (line) => line.trim().isNotEmpty,
                orElse: () => error.message,
              ),
            ),
          ),
        );
      }
    } on ProcessException catch (error) {
      debugPrint('ASSISTANT CLEAN SCAN FAILED: ${error.message}');
      update(current.copyWith(status: TaskStatus.failed, error: error.message));
    } finally {
      _tasks.remove(item.id);
    }
  }

  AssistantTaskItem _startTask(FolderTask task) {
    final item = AssistantTaskItem(_nextId++, task);
    // The caller adds the item first; the run then updates it in place.
    scheduleMicrotask(() => unawaited(_runTask(item)));
    return item;
  }

  /// The card just added came from item [from] and needs its permission.
  void _keepGrant(int from) {
    if (_grants[from] case final grant?) _grants[state.items.last.id] = grant;
  }

  AssistantProposalItem? _proposal(int id) {
    for (final item in state.items) {
      if (item is AssistantProposalItem && item.id == id) return item;
    }
    return null;
  }

  void _add(AssistantItem item) =>
      state = state.copyWith(items: [...state.items, item]);

  void _replace(AssistantItem item) => state = state.copyWith(
    items: [
      for (final existing in state.items)
        existing.id == item.id ? item : existing,
    ],
  );
}

final assistantControllerProvider =
    NotifierProvider<AssistantController, AssistantState>(
      AssistantController.new,
    );

/// What a lookup found, told to the model in a few lines. Nothing secret:
/// connections carry no passwords.
String describeInfoForModel(AssistantInfo info) {
  const shown =
      'Bu bilgi kullanıcıya kart olarak gösterildi, tekrar yazma. '
      'Kullanıcının istediği başka bir işlem varsa şimdi ilgili aracı çağır; '
      'yoksa tek kısa cümle yaz.';
  String two(int value) => value.toString().padLeft(2, '0');
  String when(SyncSchedule schedule) {
    final time = '${two(schedule.hour)}:${two(schedule.minute)}';
    return switch (schedule.type) {
      SyncScheduleType.manual => 'elle',
      SyncScheduleType.daily => 'her gün $time',
      SyncScheduleType.weekly =>
        'haftalık, günler ${(schedule.weekdays.toList()..sort()).join(',')}, '
            '$time',
      SyncScheduleType.once => 'bir kez, ${schedule.onceAt ?? time}',
    };
  }

  final lines = switch (info) {
    SyncJobListInfo(:final jobs) when jobs.isEmpty => ['Kayıtlı iş yok.'],
    SyncJobListInfo(:final jobs) => [
      'Kayıtlı işler:',
      for (final job in jobs)
        '- ${job.name}: ${job.source.path} -> ${job.destination.path}, '
            '${when(job.schedule)}',
    ],
    ConnectionListInfo(:final connections) when connections.isEmpty => [
      'Kayıtlı bağlantı yok.',
    ],
    ConnectionListInfo(:final connections) => [
      'Kayıtlı bağlantılar:',
      for (final profile in connections)
        '- ${profile.name}: ${profile.type.name}'
            '${profile.host == null ? '' : ' ${profile.host}'}',
    ],
    PackageListInfo(:final packages) when packages.isEmpty => [
      'Bu adla program bulunamadı.',
    ],
    PackageListInfo(:final packages) => [
      'Bulunan programlar:',
      for (final package in packages)
        '- ${package.name} (${package.id})'
            '${package.installed ? ', kurulu' : ''}'
            '${package.description == null ? '' : ': ${package.description}'}',
      'Kullanıcı birini kurmak isterse install_program çağır.',
    ],
    SyncReportInfo(report: null) => ['Henüz rapor yok.'],
    SyncReportInfo(:final report?) => [
      'Rapor: ${report.jobName}, ${report.outcome.name}, '
          '${report.createdFiles} yeni, ${report.updatedFiles} güncellendi, '
          '${report.failedFiles} hata.',
    ],
  };
  return [...lines, shown].join('\n');
}
