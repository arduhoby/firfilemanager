import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/llama_server.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:fir_file_manager/core/platform/mole.dart';
import 'package:fir_file_manager/core/platform/package_manager.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_planner.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

// Shortened from real `mo` 1.52 output on macOS.
const _cleanOutput = '''
\x1B[1;35mClean Your Mac\x1B[0m

Dry Run Mode, Preview only, no deletions

◎ System caches need sudo, run sudo -v && mo clean --dry-run for full preview

➤ User essentials
  → User app cache · 12 items, 1.19GB dry
  → User app logs · 5 items, 62KB dry
  ◎ Mail Downloads · skipped (sizing unavailable)

➤ Browsers
  → Chrome cache · 796.3MB dry

➤ Developer tools
  → npm cache · would clean
  ⊙ Android NDK versions · 2 found (Android Studio → SDK Manager)

➤ Cloud & Office
  ✓ Nothing to clean

======================================================================
Dry run complete - no changes made
Potential space: 6.36GB | Items: 153 | Categories: 5
======================================================================
''';

const _listOutput = '''
[
  {"name": "VLC", "bundle_id": "org.videolan.vlc", "source": "App", "uninstall_name": "VLC", "path": "/Applications/VLC.app", "size": "144.6MB"},
  {"name": "Remote 4 VLC", "bundle_id": "unknown", "source": "App", "uninstall_name": "Remote 4 VLC", "path": "/Applications/Remote 4 VLC.app", "size": "26.1MB"},
  {"name": "Telegram", "bundle_id": "ru.keepcoder.Telegram", "source": "App", "uninstall_name": "Telegram", "path": "/Applications/Telegram.app", "size": "152.6MB"},
  {"name": "Telegram Lite", "bundle_id": "x", "source": "App", "uninstall_name": "Telegram Lite", "path": "/Applications/Telegram Lite.app", "size": "1MB"}
]
''';

String _uninstallOutput(String path) =>
    '''
→ DRY RUN MODE, No app files or settings will be modified

◎ Matched 1 app(s):
1. VLC  144.6MB  |  Last: 12m ago

Proceed with uninstallation? [y/N]
Files to be removed:

◎ VLC , 144.6MB
  ✓ $path , 144.6MB
  ✓ /Users/u/Library/Preferences/org.videolan.vlc.plist , 4KB

➤ Remove 1 app, 144.6MB  Enter confirm, ESC cancel:

======================================================================
Uninstall dry run complete
Would remove 1 app, would free 144.6MB: VLC
======================================================================
''';

class _Call {
  _Call(this.arguments, this.environment, this.input);

  final List<String> arguments;
  final Map<String, String>? environment;
  final String? input;
}

/// Answers like `mo`, and records each call with its input.
class _FakeMole implements CommandRunner {
  final calls = <_Call>[];
  String appPath = '/Applications/VLC.app';
  void Function()? onUninstall;

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  }) async {
    calls.add(_Call(arguments, environment, null));
    final out = arguments.join(' ') == 'uninstall --list'
        ? _listOutput.replaceAll('/Applications/VLC.app', appPath)
        : '';
    return ProcessResult(0, 0, out, '');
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
    calls.add(_Call(arguments, environment, input));
    final out = switch (arguments) {
      ['clean', '--dry-run'] => _cleanOutput,
      ['uninstall', '--dry-run', _] => _uninstallOutput(appPath),
      ['uninstall', _] => 'Removing VLC\nMoved to Trash',
      ['clean'] => 'Cleaning\nDone',
      _ => '',
    };
    out.split('\n').forEach(onLine);
    if (arguments.length == 2 && arguments.first == 'uninstall') {
      onUninstall?.call();
    }
    return 0;
  }
}

class _ScriptedModel extends LocalModelService {
  _ScriptedModel()
    : super(
        config: () async =>
            const LlamaServerConfig(serverPath: '', modelPath: ''),
      );

  final List<AiReply> replies = [];

  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
    bool thinking = false,
  }) async => replies.removeAt(0);
}

AiReply _call(String tool, [Map<String, Object?> arguments = const {}]) =>
    AiReply(
      text: '',
      toolCalls: [AiToolCall(id: 'c', name: tool, arguments: arguments)],
    );

void main() {
  group('Mole output', () {
    test('a clean preview lists what would go, by section', () {
      final preview = parseCleanPreview(_cleanOutput);
      expect(preview.items.map((item) => item.label), [
        'User app cache',
        'User app logs',
        'Chrome cache',
        'npm cache',
      ]);
      expect(preview.items.first.section, 'User essentials');
      expect(preview.items.first.detail, '12 items, 1.19GB');
      expect(preview.items[3].detail, 'would clean');
      expect(preview.items[2].bytes, (796.3 * 1024 * 1024).round());
      expect(preview.potential, '6.36GB');
      expect(preview.systemSkipped, isTrue);
    });

    test('apps and an uninstall preview are read', () {
      final apps = parseMoleApps(_listOutput);
      expect(apps, hasLength(4));
      expect(apps.first.uninstallName, 'VLC');
      final preview = parseUninstallPreview(
        apps.first,
        _uninstallOutput('/Applications/VLC.app'),
      );
      expect(preview.files, [
        ('/Applications/VLC.app', '144.6MB'),
        ('/Users/u/Library/Preferences/org.videolan.vlc.plist', '4KB'),
      ]);
      expect(preview.total, '144.6MB');
      expect(parseMoleApps('Error: nope'), isEmpty);
    });

    test('sizes count in 1024s', () {
      expect(parseMoleSize('62KB'), 62 * 1024);
      expect(parseMoleSize('2 items, 1GB'), 1024 * 1024 * 1024);
      expect(parseMoleSize('would clean'), isNull);
    });

    test('Mole always runs in Trash mode with a full PATH', () async {
      final runner = _FakeMole();
      await Mole('/opt/homebrew/bin/mo', runner: runner).clean(onLine: (_) {});
      final environment = runner.calls.single.environment!;
      expect(environment['MOLE_DELETE_MODE'], 'trash');
      expect(environment['PATH'], startsWith('/opt/homebrew/bin:'));
    });
  });

  group('assistant', () {
    late Directory home;
    late _ScriptedModel model;
    late _FakeMole runner;
    late ProviderContainer container;

    ProviderContainer make({bool installed = true}) {
      final local = LocalProvider(homePathOverride: home.path);
      final mole = Mole('/opt/homebrew/bin/mo', runner: runner);
      final made = ProviderContainer(
        overrides: [
          localModelServiceProvider.overrideWithValue(model),
          assistantContextProvider.overrideWithValue(
            () async => AssistantContext(
              active: AssistantPanel(provider: local, path: home.path),
              local: local,
              mole: () => installed ? mole : null,
            ),
          ),
          assistantRefreshPanelsProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(made.dispose);
      return made;
    }

    setUp(() {
      home = Directory.systemTemp.createTempSync('fir-assistant-mole-');
      model = _ScriptedModel();
      runner = _FakeMole();
    });
    tearDown(() => home.deleteSync(recursive: true));

    List<AssistantItem> items() =>
        container.read(assistantControllerProvider).items;

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('a cleanup is previewed, then runs only after approval', () async {
      model.replies.add(_call(AssistantTools.cleanUp));
      container = make();
      final controller = container.read(assistantControllerProvider.notifier);

      await controller.send('bilgisayarımı temizle');
      await settle();

      final scan = items().whereType<AssistantCleanScanItem>().single;
      expect(scan.status, TaskStatus.done);
      expect(scan.preview!.potential, '6.36GB');
      final card = items().last as AssistantProposalItem;
      expect(card.proposal, isA<CleanProposal>());
      expect(runner.calls.map((c) => c.arguments.join(' ')), [
        'clean --dry-run',
      ]);

      await controller.approve(card.id);

      expect(runner.calls.last.arguments, ['clean']);
      expect(runner.calls.last.environment!['MOLE_DELETE_MODE'], 'trash');
      final done = items().last as AssistantProposalItem;
      expect(done.status, ProposalStatus.done);
      expect(done.output, contains('Done'));
    });

    test('an app is removed to the Trash after approval', () async {
      final app = Directory('${home.path}/VLC.app')..createSync();
      runner
        ..appPath = app.path
        ..onUninstall = () => app.deleteSync();
      model.replies.add(_call(AssistantTools.uninstallApp, {'name': 'vlc'}));
      container = make();
      final controller = container.read(assistantControllerProvider.notifier);

      await controller.send('VLC uygulamasını kaldır');

      final card = items().last as AssistantProposalItem;
      final proposal = card.proposal as UninstallAppProposal;
      expect(proposal.preview.app.name, 'VLC');
      expect(proposal.preview.files, hasLength(2));
      expect(runner.calls.last.input, 'y\n');
      expect(app.existsSync(), isTrue);

      await controller.approve(card.id);

      expect(runner.calls.last.arguments, ['uninstall', 'VLC']);
      expect(
        (items().last as AssistantProposalItem).status,
        ProposalStatus.done,
      );
    });

    test('an app still in place after Mole ran is a failure', () async {
      final app = Directory('${home.path}/VLC.app')..createSync();
      runner.appPath = app.path;
      model.replies.add(_call(AssistantTools.uninstallApp, {'name': 'VLC'}));
      container = make();
      final controller = container.read(assistantControllerProvider.notifier);
      await controller.send('VLC kaldır');
      await controller.approve(items().last.id);
      expect(
        (items().last as AssistantProposalItem).status,
        ProposalStatus.failed,
      );
    });

    test('unknown, ambiguous and missing Mole are refused', () async {
      model.replies
        ..add(_call(AssistantTools.uninstallApp, {'name': 'Photoshop'}))
        ..add(_call(AssistantTools.uninstallApp, {'name': 'Telegr'}))
        ..add(_call(AssistantTools.cleanUp));
      container = make();
      final controller = container.read(assistantControllerProvider.notifier);

      await controller.send('Photoshop kaldır');
      expect(
        (items().last as AssistantRefusalItem).refusal.reason,
        AssistantRefusalReason.appNotFound,
      );
      await controller.send('Telegr kaldır');
      final ambiguous = (items().last as AssistantRefusalItem).refusal;
      expect(ambiguous.reason, AssistantRefusalReason.appAmbiguous);
      expect(ambiguous.detail, 'Telegram, Telegram Lite');

      container = make(installed: false);
      await container
          .read(assistantControllerProvider.notifier)
          .send('temizlik yap');
      expect(
        (items().last as AssistantRefusalItem).refusal.reason,
        AssistantRefusalReason.noMole,
      );
    });

    test('cleanup words call for the Mole tools', () {
      for (final question in [
        'Önbellekleri temizle',
        'Telegram uygulamasını kaldır',
        'Mac te yer aç',
      ]) {
        final names = {
          for (final tool in AssistantTools.forQuestion(question)) tool.name,
        };
        expect(names, contains(AssistantTools.cleanUp), reason: question);
        expect(names, contains(AssistantTools.uninstallApp), reason: question);
      }
    });
  });
}
