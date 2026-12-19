import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/llama_server.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_planner.dart';
import 'package:fir_file_manager/features/assistant/assistant_schedule.dart';
import 'package:fir_file_manager/features/assistant/assistant_sync_jobs.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
import 'package:fir_file_manager/features/file_operations/sync_job_models.dart';
import 'package:fir_file_manager/features/file_operations/sync_models.dart';
import 'package:fir_file_manager/features/file_operations/sync_scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

SyncJob _job(String name, {String id = 'j1'}) => SyncJob(
  id: id,
  name: name,
  source: const SyncEndpoint(
    providerId: 'local',
    path: '/a',
    displayName: 'Yerel',
  ),
  destination: const SyncEndpoint(
    providerId: 'local',
    path: '/b',
    displayName: 'Yerel',
  ),
  selectionPolicy: const SyncSelectionPolicy(),
  includedPaths: const {},
  excludedPaths: const {},
  schedule: const SyncSchedule(),
  enabled: true,
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

SyncRunReport _report(
  SyncJob job, {
  SyncRunOutcome outcome = SyncRunOutcome.success,
  DateTime? at,
  List<SyncFileFailure> failures = const [],
}) => SyncRunReport(
  id: 'r-${at?.millisecondsSinceEpoch ?? 0}',
  jobId: job.id,
  jobName: job.name,
  trigger: SyncRunTrigger.manual,
  startedAt: (at ?? DateTime(2026, 12, 1)).subtract(const Duration(minutes: 2)),
  completedAt: at ?? DateTime(2026, 12, 1),
  outcome: outcome,
  scannedFiles: 10,
  selectedFiles: 3,
  createdFiles: 2,
  updatedFiles: 1,
  failedFiles: failures.length,
  transferredBytes: 2048,
  failures: failures,
);

/// Records what the assistant saved and ran.
class _FakeJobs implements AssistantSyncJobs {
  final saved = <String>[];
  Object? saveError;
  SyncRunReport? nextReport;

  @override
  Future<SyncJob> save({
    required String name,
    required StorageProvider sourceProvider,
    required String sourcePath,
    required StorageProvider destinationProvider,
    required String destinationPath,
    required SyncSchedule schedule,
  }) async {
    if (saveError case final error?) throw error;
    saved.add('$name|$sourcePath|$destinationPath|${schedule.type.name}');
    return _job(name);
  }

  @override
  Future<SyncRunReport> run(SyncJob job) async => nextReport!;
}

class _ScriptedModel extends LocalModelService {
  _ScriptedModel()
    : super(
        config: () async =>
            const LlamaServerConfig(serverPath: '', modelPath: ''),
      );

  final List<AiReply> replies = [];
  final List<List<AiMessage>> asked = [];

  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
    bool thinking = false,
  }) async {
    asked.add(messages);
    return replies.removeAt(0);
  }
}

AiReply _call(String name, Map<String, Object?> arguments) => AiReply(
  text: '',
  toolCalls: [AiToolCall(id: 'c', name: name, arguments: arguments)],
);

void main() {
  final now = DateTime(2026, 12, 17, 15, 30); // a Thursday

  group('schedule from the model', () {
    SyncSchedule? parse(Map<String, Object?> arguments) =>
        switch (parseAssistantSchedule(arguments, now)) {
          ValidSchedule(:final schedule) => schedule,
          InvalidSchedule() => null,
        };

    test('daily at a time written several ways', () {
      for (final time in ['02:00', '2', '02.00', '2:00']) {
        final schedule = parse({'schedule': 'daily', 'time': time})!;
        expect(
          (schedule.type, schedule.hour, schedule.minute),
          (SyncScheduleType.daily, 2, 0),
        );
      }
    });

    test('weekly days as numbers or Turkish names', () {
      final schedule = parse({
        'schedule': 'weekly',
        'time': '21:30',
        'weekdays': ['Pazartesi', 'cuma', 7, 'SALI'],
      })!;
      expect(schedule.weekdays, {
        DateTime.monday,
        DateTime.friday,
        DateTime.sunday,
        DateTime.tuesday,
      });
    });

    test('once without a date is the next time it comes', () {
      expect(
        parse({'schedule': 'once', 'time': '18:00'})!.onceAt,
        DateTime(2026, 12, 17, 18),
      );
      expect(
        parse({'schedule': 'once', 'time': '09:00'})!.onceAt,
        DateTime(2026, 12, 18, 9),
      );
    });

    test('manual needs no time', () {
      expect(parse({'schedule': 'manual'})!.type, SyncScheduleType.manual);
      expect(parse({})!.type, SyncScheduleType.manual);
    });

    test('what cannot be used is reported, not guessed', () {
      for (final arguments in <Map<String, Object?>>[
        {'schedule': 'daily'},
        {'schedule': 'daily', 'time': '25:00'},
        {'schedule': 'weekly', 'time': '10:00'},
        {
          'schedule': 'weekly',
          'time': '10:00',
          'weekdays': ['bazen'],
        },
        {'schedule': 'once', 'time': '10:00', 'date': '2020-01-01'},
        {'schedule': 'hourly', 'time': '10:00'},
      ]) {
        expect(
          parseAssistantSchedule(arguments, now),
          isA<InvalidSchedule>(),
          reason: '$arguments',
        );
      }
    });
  });

  group('planner', () {
    late Directory home;
    late LocalProvider local;
    final jobs = [_job('Fotoğraf yedeği'), _job('Belgeler → NAS', id: 'j2')];

    setUp(() {
      home = Directory.systemTemp.createTempSync('fir-assistant-jobs-');
      for (final folder in ['Pictures', 'Documents', 'Pictures/2026']) {
        Directory('${home.path}/$folder').createSync();
      }
      File('${home.path}/Documents/a.txt').writeAsStringSync('a');
      local = LocalProvider(homePathOverride: home.path);
    });

    tearDown(() => home.deleteSync(recursive: true));

    Future<AssistantPlan> plan(
      String tool,
      Map<String, Object?> arguments, {
      List<SyncRunReport> reports = const [],
    }) => AssistantPlanner(
      AssistantContext(
        active: AssistantPanel(provider: local, path: home.path),
        local: local,
        syncJobs: jobs,
        syncReports: reports,
      ),
      now: () => now,
    ).plan(AiToolCall(id: 'c', name: tool, arguments: arguments));

    test('a scheduled job between two folders', () async {
      final result = await plan(AssistantTools.saveJob, {
        'source': 'Resimler',
        'destination': 'Belgeler',
        'schedule': 'daily',
        'time': '02:00',
      });

      final proposal = result as SaveSyncJobProposal;
      expect(proposal.sourcePath, '${home.path}/Pictures');
      expect(proposal.destinationPath, '${home.path}/Documents');
      expect(proposal.schedule.hour, 2);
      expect(proposal.name, 'Pictures → Documents');
    });

    test('a job into its own source is refused', () async {
      final result = await plan(AssistantTools.saveJob, {
        'source': 'Resimler',
        'destination': 'Resimler/2026',
        'schedule': 'manual',
      });

      expect(
        (result as AssistantRefusal).reason,
        AssistantRefusalReason.sameFolder,
      );
    });

    test('files and missing folders are refused', () async {
      final file = await plan(AssistantTools.saveJob, {
        'source': 'Belgeler/a.txt',
        'destination': 'Resimler',
      });
      final missing = await plan(AssistantTools.saveJob, {
        'source': 'Yok',
        'destination': 'Resimler',
      });

      expect(
        (file as AssistantRefusal).reason,
        AssistantRefusalReason.notAFolder,
      );
      expect(
        (missing as AssistantRefusal).reason,
        AssistantRefusalReason.notFound,
      );
    });

    test('a taken name and a bad time are refused', () async {
      final taken = await plan(AssistantTools.saveJob, {
        'source': 'Resimler',
        'destination': 'Belgeler',
        'name': 'fotoğraf yedeği',
      });
      final badTime = await plan(AssistantTools.saveJob, {
        'source': 'Resimler',
        'destination': 'Belgeler',
        'schedule': 'daily',
        'time': 'gece',
      });

      expect(
        (taken as AssistantRefusal).reason,
        AssistantRefusalReason.jobNameTaken,
      );
      expect(
        (badTime as AssistantRefusal).reason,
        AssistantRefusalReason.invalidSchedule,
      );
    });

    test('running finds a job by part of its name', () async {
      final result = await plan(AssistantTools.runJob, {'name': 'fotoğraf'});
      final missing = await plan(AssistantTools.runJob, {'name': 'müzik'});

      expect((result as RunSyncJobProposal).job.id, 'j1');
      expect(
        (missing as AssistantRefusal).reason,
        AssistantRefusalReason.jobNotFound,
      );
    });

    test('listing and reports only read', () async {
      final newest = _report(jobs[1], at: DateTime(2026, 12, 16));
      final older = _report(jobs[0], at: DateTime(2026, 12, 10));

      final list = await plan(AssistantTools.listJobs, {});
      final latest = await plan(
        AssistantTools.showReport,
        {},
        reports: [newest, older],
      );
      final forJob = await plan(
        AssistantTools.showReport,
        {'name': 'Fotoğraf yedeği'},
        reports: [newest, older],
      );

      expect((list as SyncJobListInfo).jobs, jobs);
      expect((latest as SyncReportInfo).report, newest);
      expect((forJob as SyncReportInfo).report, older);
      expect(forJob.jobName, 'Fotoğraf yedeği');
    });
  });

  group('controller', () {
    late Directory home;
    late _FakeJobs fakeJobs;
    late _ScriptedModel model;
    late ProviderContainer container;
    final job = _job('Fotoğraf yedeği');

    AssistantController controller() =>
        container.read(assistantControllerProvider.notifier);
    List<AssistantItem> items() =>
        container.read(assistantControllerProvider).items;

    setUp(() {
      home = Directory.systemTemp.createTempSync('fir-assistant-jobs-ui-');
      Directory('${home.path}/Pictures').createSync();
      Directory('${home.path}/Documents').createSync();
      final local = LocalProvider(homePathOverride: home.path);
      fakeJobs = _FakeJobs();
      model = _ScriptedModel();
      container = ProviderContainer(
        overrides: [
          localModelServiceProvider.overrideWithValue(model),
          assistantSyncJobsProvider.overrideWithValue(fakeJobs),
          assistantContextProvider.overrideWithValue(
            () async => AssistantContext(
              active: AssistantPanel(provider: local, path: home.path),
              local: local,
              syncJobs: [job],
            ),
          ),
          assistantRefreshPanelsProvider.overrideWithValue(() async {}),
        ],
      );
    });

    tearDown(() {
      container.dispose();
      home.deleteSync(recursive: true);
    });

    test(
      'the model sees today, and a job is saved only when approved',
      () async {
        model.replies.add(
          _call(AssistantTools.saveJob, {
            'source': 'Resimler',
            'destination': 'Belgeler',
            'schedule': 'weekly',
            'time': '21:00',
            'weekdays': [5],
          }),
        );

        await controller().send('resimleri her cuma 21de belgelere yedekle');
        expect(model.asked.single.first.content, contains('Bugün: '));
        expect(fakeJobs.saved, isEmpty);

        await controller().approve(items().last.id);

        expect(fakeJobs.saved, [
          'Pictures → Documents|${home.path}/Pictures|${home.path}/Documents|'
              'weekly',
        ]);
        expect(
          (items().last as AssistantProposalItem).status,
          ProposalStatus.done,
        );
      },
    );

    test('a model that looks first gets the list and then saves', () async {
      model.replies
        ..add(
          const AiReply(
            text: 'Önce kayıtlı işlere bakayım.',
            native: 'as the service wrote it',
            toolCalls: [
              AiToolCall(id: 'l', name: AssistantTools.listJobs, arguments: {}),
            ],
          ),
        )
        ..add(
          _call(AssistantTools.saveJob, {
            'source': 'Resimler',
            'destination': 'Belgeler',
            'schedule': 'daily',
            'time': '02:00',
          }),
        );

      await controller().send('resimleri her gece 2de belgelere yedekle');

      final followUp = model.asked.last;
      expect(followUp.last.role, AiRole.tool);
      expect(followUp.last.toolCallId, 'l');
      expect(followUp[followUp.length - 2].native, 'as the service wrote it');
      expect(followUp.last.content, contains('Fotoğraf yedeği'));
      expect(
        items().whereType<AssistantReplyItem>(),
        isEmpty,
        reason: 'the "let me look" text is not shown',
      );
      expect(items()[1], isA<AssistantJobListItem>());
      expect(
        (items().last as AssistantProposalItem).proposal,
        isA<SaveSyncJobProposal>(),
      );
    });

    test('a schedule the system refuses fails the card', () async {
      fakeJobs.saveError = const SyncScheduleException('launchctl failed');
      model.replies.add(
        _call(AssistantTools.saveJob, {
          'source': 'Resimler',
          'destination': 'Belgeler',
          'schedule': 'daily',
          'time': '02:00',
        }),
      );
      await controller().send('her gece yedekle');

      await controller().approve(items().last.id);

      final card = items().last as AssistantProposalItem;
      expect(card.status, ProposalStatus.failed);
      expect(card.error, contains('launchctl failed'));
    });

    test('running a job shows its report', () async {
      fakeJobs.nextReport = _report(
        job,
        outcome: SyncRunOutcome.partialFailure,
        failures: const [
          SyncFileFailure(relativePath: 'a.jpg', message: 'Permission denied'),
        ],
      );
      model.replies.add(_call(AssistantTools.runJob, {'name': 'fotoğraf'}));
      await controller().send('fotoğraf yedeğini şimdi çalıştır');
      final cardId = items().last.id;

      await controller().approve(cardId);

      final card = items().firstWhere((item) => item.id == cardId);
      expect((card as AssistantProposalItem).status, ProposalStatus.failed);
      final report = items().last as AssistantReportItem;
      expect(report.report!.failedFiles, 1);
    });

    test('"Save as a job" puts a request in the field and opens the panel', () {
      controller().suggest('Resimler klasörünü her gün eşitle');

      final state = container.read(assistantControllerProvider);
      expect(state.draft, 'Resimler klasörünü her gün eşitle');
      expect(state.open, isTrue);
      controller().draftTaken();
      expect(container.read(assistantControllerProvider).draft, isNull);
    });
  });

  test('a job stores "local" or the connection id', () {
    expect(syncProviderId(LocalProvider()), 'local');
  });
}
