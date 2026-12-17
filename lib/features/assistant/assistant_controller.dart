import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/ai_exception.dart';
import '../../core/ai/ai_models.dart';
import '../../core/ai/local_model_service.dart';
import '../../core/storage/models/transfer_progress.dart';
import '../../core/storage/storage_provider.dart';
import '../../core/storage/storage_provider_service.dart';
import '../file_operations/file_operations_service.dart';
import '../file_operations/file_operations_state.dart';
import '../file_operations/sync_job_models.dart';
import '../file_operations/sync_repositories.dart';
import '../shell_adaptive/panel_controller.dart';
import '../shell_adaptive/panel_storage_provider.dart';
import 'assistant_context.dart';
import 'assistant_error_report.dart';
import 'assistant_executor.dart';
import 'assistant_planner.dart';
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

enum ProposalStatus { pending, running, done, failed, declined }

class AssistantProposalItem extends AssistantItem {
  const AssistantProposalItem(
    super.id,
    this.proposal, {
    this.status = ProposalStatus.pending,
    this.error,
  });

  final AssistantProposal proposal;
  final ProposalStatus status;

  /// Why the operation failed, when it did.
  final String? error;

  AssistantProposalItem copyWith({ProposalStatus? status, String? error}) =>
      AssistantProposalItem(
        id,
        proposal,
        status: status ?? this.status,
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
    await jobs.loaded;
    await history.loaded;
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
      local: ref.read(localStorageProviderProvider),
      syncJobs: ref.read(syncJobRepositoryProvider),
      syncReports: reports,
    );
  };
});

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

/// The assistant conversation: questions go to the local model, tool calls
/// become proposals, and approved proposals run through the operation
/// engine. Nothing runs without the user's approval.
class AssistantController extends Notifier<AssistantState> {
  var _nextId = 0;

  /// How many earlier questions and answers the model sees.
  static const historyTurns = 6;

  @override
  AssistantState build() => const AssistantState();

  void toggle() => state = state.copyWith(open: !state.open);

  void close() => state = state.copyWith(open: false);

  void clear() => state = state.copyWith(items: const []);

  Future<void> send(String text) async {
    final question = redactSecrets(text.trim());
    if (question.isEmpty || state.busy) return;
    await _ask(
      shown: question,
      question: question,
      system: AssistantTools.systemPromptFor(DateTime.now()),
      tools: AssistantTools.all,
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
    final history = _history();
    _add(AssistantUserItem(_nextId++, shown, kind: kind));
    state = state.copyWith(busy: true);
    try {
      final reply = await ref.read(localModelServiceProvider).chat([
        AiMessage.system(system),
        ...history,
        AiMessage.user(question),
      ], tools: tools);
      final planner = AssistantPlanner(
        await ref.read(assistantContextProvider)(),
      );
      // Without tools offered (an explanation) no call becomes a proposal.
      final calls = tools.isEmpty ? const <AiToolCall>[] : reply.toolCalls;
      for (final call in calls) {
        final plan = await planner.plan(call);
        _add(switch (plan) {
          AssistantProposal() => AssistantProposalItem(_nextId++, plan),
          AssistantRefusal() => AssistantRefusalItem(_nextId++, plan),
          SyncJobListInfo(:final jobs) => AssistantJobListItem(_nextId++, jobs),
          SyncReportInfo(:final report, :final jobName) => AssistantReportItem(
            _nextId++,
            report,
            jobName: jobName,
          ),
        });
      }
      final answer = plainModelText(reply.text);
      if (answer.isNotEmpty) _add(AssistantReplyItem(_nextId++, answer));
    } on AiException catch (error) {
      debugPrint('ASSISTANT FAILED: ${error.code.name}: ${error.message}');
      _add(AssistantErrorItem(_nextId++, error.code));
    } on StorageException catch (error) {
      debugPrint('ASSISTANT PLAN FAILED: ${error.code}: ${error.message}');
      _add(AssistantErrorItem(_nextId++, AiErrorCode.serverError));
    } finally {
      state = state.copyWith(busy: false);
    }
  }

  /// Runs proposal [id] after the user approved it.
  Future<void> approve(int id) async {
    final item = _proposal(id);
    if (item == null || item.status != ProposalStatus.pending) return;
    _replace(item.copyWith(status: ProposalStatus.running));
    switch (item.proposal) {
      case final FileOperationProposal proposal:
        await _runFileOperation(item, proposal);
      case final SyncJobProposal proposal:
        await _runSyncJob(item, proposal);
    }
    await ref.read(assistantRefreshPanelsProvider)();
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
