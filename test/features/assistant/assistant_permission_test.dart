import 'dart:async';
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_backend.dart';
import 'package:fir_file_manager/core/ai/ai_exception.dart';
import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/ai_permissions.dart';
import 'package:fir_file_manager/core/ai/ai_service.dart';
import 'package:fir_file_manager/core/ai/internet_backend.dart';
import 'package:fir_file_manager/core/database/app_database.dart';
import 'package:fir_file_manager/core/platform/mole.dart';
import 'package:fir_file_manager/core/platform/package_manager.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_error_report.dart';
import 'package:fir_file_manager/features/assistant/assistant_file_search.dart';
import 'package:fir_file_manager/features/assistant/assistant_settings.dart';
import 'package:fir_file_manager/features/assistant/assistant_sync_jobs.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
import 'package:fir_file_manager/features/file_operations/sync_job_models.dart';
import 'package:fir_file_manager/features/file_operations/sync_models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _paths = MethodChannel('plugins.flutter.io/path_provider');
const _cloud = AiModelChoice(AiService.ollamaCloud, 'big:cloud');
const _source = InternetSource.ollamaCloud('big:cloud');

class _Settings extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: false, aiModel: _cloud);

  void choose(AiModelChoice? choice) =>
      state = state.copyWith(aiModel: choice, clearAiModel: choice == null);
}

class _Model implements AiBackend {
  final replies = <AiReply>[];
  final offered = <List<String>>[];
  final asked = <List<AiMessage>>[];

  /// Runs while the model "thinks".
  Future<void> Function()? meanwhile;

  @override
  void cancel() {}

  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
  }) async {
    asked.add([...messages]);
    offered.add([for (final tool in tools) tool.name]);
    await meanwhile?.call();
    return replies.removeAt(0);
  }
}

/// Everything the doubles below did: a look around on, or a change to, the
/// computer.
final _touched = <String>[];

class _Mole implements CommandRunner {
  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  }) async {
    _touched.add('mole ${arguments.join(' ')}');
    return ProcessResult(
      0,
      0,
      '[{"name": "VLC", "bundle_id": "x", "source": "App", '
          '"uninstall_name": "VLC", "path": "/nowhere/VLC.app", '
          '"size": "1MB"}]',
      '',
    );
  }

  @override
  Future<int> stream(
    String executable,
    List<String> arguments, {
    required void Function(String line) onLine,
    Map<String, String>? environment,
    CancelToken? cancel,
    String? input,
  }) async {
    _touched.add('mole ${arguments.join(' ')}');
    (arguments.first == 'clean'
            ? [
                '➤ Browsers',
                '  → Chrome cache · 796.3MB dry',
                'Potential space: 796.3MB | Items: 1 | Categories: 1',
              ]
            : [
                'Files to be removed:',
                '◎ VLC , 1MB',
                '  ✓ /nowhere/VLC.app , 1MB',
                'Would remove 1 app, would free 1MB: VLC',
              ])
        .forEach(onLine);
    return 0;
  }
}

class _Search extends FileSearch {
  _Search();

  /// When set, a search takes until this completes.
  Completer<void>? running;
  CancelToken? token;

  @override
  Future<FileSearchResult> search(
    StorageProvider provider,
    String root,
    FileQuery query, {
    CancelToken? cancel,
    void Function(ScanProgress progress)? onProgress,
  }) async {
    _touched.add('search');
    token = cancel;
    await running?.future;
    return super.search(provider, root, query, cancel: cancel);
  }

  @override
  Future<DiskAnalysis> analyze(
    StorageProvider provider,
    String root, {
    CancelToken? cancel,
    void Function(ScanProgress progress)? onProgress,
  }) {
    _touched.add('analyze');
    return super.analyze(provider, root, cancel: cancel);
  }
}

class _Jobs implements AssistantSyncJobs {
  @override
  Future<SyncJob> save({
    required String name,
    required StorageProvider sourceProvider,
    required String sourcePath,
    required StorageProvider destinationProvider,
    required String destinationPath,
    required SyncSchedule schedule,
  }) async {
    _touched.add('save job');
    return _job;
  }

  @override
  Future<SyncRunReport> run(SyncJob job) async {
    _touched.add('run job');
    throw StateError('not in this test');
  }
}

class _Packages implements PackageManager {
  static const _vlc = PackageInfo(
    id: 'vlc',
    name: 'VLC',
    kind: PackageKind.app,
  );

  @override
  String get name => 'Homebrew';

  @override
  List<String> installCommand(PackageInfo package) => ['brew', package.id];

  @override
  Future<List<PackageInfo>> search(String query, {int limit = 8}) async {
    _touched.add('package search');
    return const [_vlc];
  }

  @override
  Future<PackageInfo?> info(String id) async {
    _touched.add('package info');
    return _vlc;
  }

  @override
  Future<void> install(
    PackageInfo package, {
    required void Function(String line) onLine,
    CancelToken? cancel,
  }) async => _touched.add('install');
}

final _job = SyncJob(
  id: 'j1',
  name: 'Yedek',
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

/// A working call of every tool.
const _calls = <String, Map<String, Object?>>{
  AssistantTools.copy: {
    'sources': ['Masaüstü/rapor.pdf'],
    'destination': 'Belgeler',
  },
  AssistantTools.move: {
    'sources': ['Masaüstü/rapor.pdf'],
    'destination': 'Belgeler',
  },
  AssistantTools.rename: {'path': 'Masaüstü/rapor.pdf', 'new_name': 'a.pdf'},
  AssistantTools.createFolder: {'path': 'Belgeler/Yeni'},
  AssistantTools.compress: {
    'sources': ['Masaüstü/rapor.pdf'],
  },
  AssistantTools.extract: {'archive': 'Masaüstü/eski.zip'},
  AssistantTools.saveJob: {
    'source': 'Masaüstü',
    'destination': 'Belgeler',
    'schedule': 'daily',
    'time': '21:00',
  },
  AssistantTools.runJob: {'name': 'Yedek'},
  AssistantTools.listJobs: {},
  AssistantTools.showReport: {'name': 'Yedek'},
  AssistantTools.prepareConnection: {'type': 'sftp', 'host': '192.168.1.5'},
  AssistantTools.listConnections: {},
  AssistantTools.scanNetwork: {},
  AssistantTools.changeSetting: {'setting': 'theme', 'value': 'dark'},
  AssistantTools.findFiles: {'name': 'rapor'},
  AssistantTools.analyzeDisk: {'folder': 'Masaüstü'},
  AssistantTools.searchPackages: {'query': 'vlc'},
  AssistantTools.installPackage: {'name': 'vlc'},
  AssistantTools.cleanUp: {},
  AssistantTools.uninstallApp: {'name': 'VLC'},
};

AiReply _call(String tool) => AiReply(
  text: '',
  toolCalls: [AiToolCall(id: 'c', name: tool, arguments: _calls[tool]!)],
);
const _text = AiReply(text: 'Tamam.', toolCalls: []);

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory home;
  late Directory data;
  late _Model model;
  late _Search search;
  late ProviderContainer container;

  AssistantController controller() =>
      container.read(assistantControllerProvider.notifier);
  List<AssistantItem> items() =>
      container.read(assistantControllerProvider).items;
  AiPermissions permissions() => container.read(aiPermissionsProvider.notifier);
  Future<void> allowData() => permissions().allowData(_source.scope, 'Ollama');
  Future<void> allowAll() async {
    await allowData();
    await permissions().setActions(_source.scope, allowed: true);
  }

  setUp(() async {
    await AppDatabase.resetForTesting();
    data = Directory.systemTemp.createTempSync('ffm_permission_db_');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      _paths,
      (call) async => data.path,
    );
    home = Directory.systemTemp.createTempSync('ffm_permission_');
    Directory('${home.path}/Desktop').createSync();
    Directory('${home.path}/Documents').createSync();
    File('${home.path}/Desktop/rapor.pdf').writeAsStringSync('pdf');
    File('${home.path}/Desktop/eski.zip').writeAsStringSync('zip');
    _touched.clear();
    model = _Model();
    search = _Search();
    final local = LocalProvider(homePathOverride: home.path);
    container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(_Settings.new),
        aiBackendProvider.overrideWithValue(model),
        assistantFileSearchProvider.overrideWithValue(search),
        assistantSyncJobsProvider.overrideWithValue(_Jobs()),
        assistantNetworkScanProvider.overrideWithValue(() async {
          _touched.add('network scan');
          return [];
        }),
        assistantSettingsWriterProvider.overrideWithValue(
          (change) async => _touched.add('setting'),
        ),
        assistantContextProvider.overrideWithValue(
          () async => AssistantContext(
            active: AssistantPanel(provider: local, path: home.path),
            local: local,
            syncJobs: [_job],
            settings: container.read(settingsProvider),
            packageManager: () async => _Packages(),
            mole: () => Mole('/mo', runner: _Mole()),
          ),
        ),
        assistantRefreshPanelsProvider.overrideWithValue(
          () async => _touched.add('refresh'),
        ),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await AppDatabase.resetForTesting();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(_paths, null);
    home.deleteSync(recursive: true);
    data.deleteSync(recursive: true);
  });

  List<String> files() => [
    for (final entry in home.listSync(recursive: true))
      entry.path.substring(home.path.length),
  ]..sort();

  test('every tool has a call in these tests', () {
    expect(_calls.keys.toSet(), {
      for (final tool in AssistantTools.all) tool.name,
    });
  });

  test('without the data permission nothing is sent', () async {
    await controller().send('masaüstünü sırala');
    await controller().explain(
      const AssistantErrorReport(message: 'HTTP 423', target: '/gizli'),
    );

    expect(model.asked, isEmpty);
    expect(
      items().whereType<AssistantErrorItem>().map((item) => item.code),
      everyElement(AiErrorCode.dataNotAllowed),
    );
  });

  group('without the action permission', () {
    test('the question waits for the answer on the card', () async {
      await allowData();
      await controller().send('raporu kopyala');

      expect(items().last, isA<AssistantPermissionItem>());
      expect(model.asked, isEmpty);
      expect(container.read(assistantControllerProvider).busy, isFalse);
    });

    test('an explanation needs none', () async {
      await allowData();
      model.replies.add(_text);
      await controller().explain(
        const AssistantErrorReport(message: 'HTTP 423'),
      );
      expect(items().last, isA<AssistantReplyItem>());
    });

    for (final tool in _calls.keys) {
      test('$tool is not offered and does not run', () async {
        await allowData();
        final before = files();
        await controller().send('raporu kopyala');
        model.replies.add(_call(tool));

        await controller().answerPermission(
          items().last.id,
          PermissionAnswer.no,
        );
        await pumpEventQueue();

        expect(model.offered.single, isEmpty);
        expect(model.asked.single.first.content, AssistantTools.chatOnlyPrompt);
        expect(items(), hasLength(3));
        expect(
          (items().last as AssistantErrorItem).code,
          AiErrorCode.actionsNotAllowed,
        );
        expect(_touched, isEmpty);
        expect(files(), before);
      });

      test('$tool does not run when it is taken back meanwhile', () async {
        await allowAll();
        final before = files();
        model
          ..replies.add(_call(tool))
          ..meanwhile = () =>
              permissions().setActions(_source.scope, allowed: false);

        await controller().send('raporu kopyala');
        await pumpEventQueue();

        expect(model.offered.single, isNotEmpty);
        expect(
          (items().last as AssistantErrorItem).code,
          AiErrorCode.actionsNotAllowed,
        );
        expect(_touched, isEmpty);
        expect(files(), before);
      });
    }

    test('no is kept until the conversation is cleared', () async {
      await allowData();
      model.replies.addAll([_text, _text]);
      await controller().send('bir');
      await controller().answerPermission(items().last.id, PermissionAnswer.no);
      await controller().send('iki');
      expect(items().last, isA<AssistantReplyItem>());

      controller().clear();
      await controller().send('üç');
      expect(items().last, isA<AssistantPermissionItem>());
    });
  });

  group('with the action permission', () {
    /// Asks for [tool] and returns the card it leads to, if any.
    Future<AssistantProposalItem?> cardOf(String tool) async {
      model.replies.addAll([_call(tool), _text]);
      await controller().send('raporu kopyala');
      for (var i = 0; i < 100; i++) {
        final running = items().any(
          (item) =>
              (item is AssistantTaskItem &&
                  item.status == TaskStatus.running) ||
              (item is AssistantCleanScanItem &&
                  item.status == TaskStatus.running),
        );
        if (!running) break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(
        items().whereType<AssistantRefusalItem>(),
        isEmpty,
        reason: 'the call of $tool in this test must be a working one',
      );
      return items().whereType<AssistantProposalItem>().firstOrNull;
    }

    const withoutCard = {
      AssistantTools.listJobs,
      AssistantTools.showReport,
      AssistantTools.listConnections,
      AssistantTools.findFiles,
      AssistantTools.analyzeDisk,
      AssistantTools.searchPackages,
    };

    for (final tool in _calls.keys) {
      test('$tool works, and its card not after a withdrawal', () async {
        await allowAll();
        final card = await cardOf(tool);
        if (withoutCard.contains(tool)) {
          expect(card, isNull);
          expect(items().length, greaterThan(1));
          return;
        }
        expect(card, isNotNull);
        final touched = [..._touched];
        final before = files();

        await permissions().forget(_source.scope);
        expect(controller().checkPermission(card!.id), isFalse);
        await controller().approve(card.id);

        expect(
          items()
              .whereType<AssistantProposalItem>()
              .firstWhere((item) => item.id == card.id)
              .status,
          ProposalStatus.declined,
        );
        expect(_touched, touched);
        expect(files(), before);
      });
    }

    test('approving is refused even when nothing closed the card', () async {
      await allowAll();
      final card = await cardOf(AssistantTools.copy);
      await permissions().setActions(_source.scope, allowed: false);

      await controller().approve(card!.id);

      expect(File('${home.path}/Documents/rapor.pdf').existsSync(), isFalse);
      expect(
        (items().last as AssistantErrorItem).code,
        AiErrorCode.actionsNotAllowed,
      );
    });

    test('an installation from a search result needs it too', () async {
      await allowAll();
      await cardOf(AssistantTools.searchPackages);
      final list = items().whereType<AssistantPackageListItem>().single;
      void install() => controller().proposeInstall(
        list.info.manager,
        list.info.packages.first,
        from: list.id,
      );
      install();
      final card = items().last as AssistantProposalItem;
      await permissions().forget(_source.scope);

      install();
      expect(items().whereType<AssistantProposalItem>(), hasLength(1));
      await controller().approve(card.id);
      expect(_touched, isNot(contains('install')));
    });

    test('a running search stops when it is taken back', () async {
      await allowAll();
      search.running = Completer();
      model.replies.add(_call(AssistantTools.findFiles));
      await controller().send('raporu kopyala');
      await pumpEventQueue();
      expect(search.token!.isCancelled, isFalse);

      await permissions().setActions(_source.scope, allowed: false);
      await pumpEventQueue();

      expect(search.token!.isCancelled, isTrue);
      search.running!.complete();
      await pumpEventQueue();
    });

    test('always still asks for approval of each operation', () async {
      await allowData();
      model.replies.add(_call(AssistantTools.copy));
      await controller().send('raporu kopyala');
      await controller().answerPermission(
        items().last.id,
        PermissionAnswer.always,
      );

      expect(permissions().allowsActions(_source.scope), isTrue);
      final card = items().last as AssistantProposalItem;
      expect(card.status, ProposalStatus.pending);
      expect(File('${home.path}/Documents/rapor.pdf').existsSync(), isFalse);

      await controller().approve(card.id);
      expect(File('${home.path}/Documents/rapor.pdf').existsSync(), isTrue);
    });

    test('only this time ends with the question', () async {
      await allowData();
      model.replies.add(_call(AssistantTools.copy));
      await controller().send('raporu kopyala');
      await controller().answerPermission(
        items().last.id,
        PermissionAnswer.once,
      );
      final card = items().last as AssistantProposalItem;
      expect(permissions().allowsActions(_source.scope), isFalse);

      await controller().send('bir daha kopyala');
      expect(items().last, isA<AssistantPermissionItem>());

      await controller().approve(card.id);
      expect(File('${home.path}/Documents/rapor.pdf').existsSync(), isTrue);
    });
  });

  test('a model on this computer is not asked about', () async {
    (container.read(settingsProvider.notifier) as _Settings).choose(
      const AiModelChoice(AiService.ollama, 'qwen3.5:4b'),
    );
    model.replies.add(_call(AssistantTools.copy));

    await controller().send('raporu kopyala');

    expect(model.offered.single, isNotEmpty);
    expect(items().last, isA<AssistantProposalItem>());
  });
}
