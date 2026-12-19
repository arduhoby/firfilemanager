import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/llama_server.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:fir_file_manager/core/platform/package_manager.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_planner.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers like brew would, and records every command.
class _FakeRunner implements CommandRunner {
  final calls = <List<String>>[];
  final Map<String, (int, String)> answers = {};
  List<String> installOutput = const ['==> Downloading', '==> Installing'];
  int installExit = 0;
  void Function()? afterInstall;

  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  }) async {
    calls.add(arguments);
    final (code, out) = answers[arguments.join(' ')] ?? (1, '');
    return ProcessResult(0, code, out, '');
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
    calls.add(arguments);
    installOutput.forEach(onLine);
    afterInstall?.call();
    return installExit;
  }
}

String _caskJson(String token, String name, {bool installed = false}) =>
    jsonEncode({
      'formulae': <Object>[],
      'casks': [
        {
          'token': token,
          'name': [name],
          'desc': 'Web browser',
          'version': '1.0',
          'installed': installed ? '1.0' : null,
          'artifacts': [
            {
              'app': ['$name.app'],
            },
          ],
        },
      ],
    });

String _formulaJson(String name, {bool installed = false}) => jsonEncode({
  'formulae': [
    {
      'name': name,
      'full_name': name,
      'desc': 'Internet file retriever',
      'versions': {'stable': '1.25.0'},
      'installed': installed
          ? [
              {'version': '1.25.0'},
            ]
          : <Object>[],
    },
  ],
  'casks': <Object>[],
});

Object? _cask(String json) =>
    ((jsonDecode(json) as Map<String, Object?>)['casks']! as List<Object?>)
        .first;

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

AiReply _call(String tool, Map<String, Object?> arguments) => AiReply(
  text: '',
  toolCalls: [AiToolCall(id: 'c', name: tool, arguments: arguments)],
);

void main() {
  late Directory apps;
  late _FakeRunner runner;
  late Homebrew brew;

  setUp(() {
    apps = Directory.systemTemp.createTempSync('fir-apps-');
    runner = _FakeRunner();
    brew = Homebrew('/brew', runner: runner, applications: apps.path);
  });
  tearDown(() => apps.deleteSync(recursive: true));

  group('package ids', () {
    test('only plain names are accepted', () {
      expect(isValidPackageId('firefox'), isTrue);
      expect(isValidPackageId('firefox@beta'), isTrue);
      expect(isValidPackageId('Mozilla.Firefox'), isTrue);
      expect(isValidPackageId('homebrew/cask/iterm2'), isTrue);
      expect(isValidPackageId('--force'), isFalse);
      expect(isValidPackageId('wget; rm -rf ~'), isFalse);
      expect(isValidPackageId('a b'), isFalse);
      expect(isValidPackageId(''), isFalse);
    });
  });

  group('Homebrew', () {
    test('the install command is the one shown', () {
      const app = PackageInfo(id: 'firefox', name: 'F', kind: PackageKind.app);
      const tool = PackageInfo(id: 'wget', name: 'w', kind: PackageKind.tool);
      expect(brew.installCommand(app), [
        'brew',
        'install',
        '--cask',
        'firefox',
      ]);
      expect(brew.installCommand(tool), ['brew', 'install', 'wget']);
    });

    test('search puts the exact name first and reads the details', () async {
      runner.answers['search --cask firefox'] = (0, 'firefox@beta\nfirefox\n');
      runner.answers['search --formula firefox'] = (0, 'firefoxpwa\n');
      runner.answers['info --json=v2 --cask firefox firefox@beta'] = (
        0,
        jsonEncode({
          'formulae': <Object>[],
          'casks': [
            _cask(_caskJson('firefox', 'Firefox')),
            _cask(_caskJson('firefox@beta', 'Firefox Beta')),
          ],
        }),
      );
      runner.answers['info --json=v2 --formula firefoxpwa'] = (
        0,
        _formulaJson('firefoxpwa'),
      );

      final found = await brew.search('firefox');

      expect(found.map((p) => p.id), ['firefox', 'firefox@beta', 'firefoxpwa']);
      expect(found.first.name, 'Firefox');
      expect(found.first.kind, PackageKind.app);
      expect(found.last.kind, PackageKind.tool);
    });

    test('an app already in Applications counts as installed', () async {
      Directory('${apps.path}/Firefox.app').createSync();
      runner.answers['info --json=v2 --cask firefox'] = (
        0,
        _caskJson('firefox', 'Firefox'),
      );
      expect((await brew.info('firefox'))!.installed, isTrue);
    });

    test('info finds tools and knows unknown names', () async {
      runner.answers['info --json=v2 --formula wget'] = (
        0,
        _formulaJson('wget', installed: true),
      );
      final wget = await brew.info('wget');
      expect(wget!.kind, PackageKind.tool);
      expect(wget.installed, isTrue);
      expect(await brew.info('nosuch'), isNull);
      expect(await brew.info('--force'), isNull);
    });

    test('a failed install reports the exit code', () async {
      runner.installExit = 1;
      const app = PackageInfo(id: 'firefox', name: 'F', kind: PackageKind.app);
      await expectLater(
        brew.install(app, onLine: (_) {}),
        throwsA(isA<PackageManagerException>()),
      );
    });
  });

  group('winget', () {
    test('its table is read by column position in any language', () {
      const output =
          'Ad                Kimlik             Sürüm      Kaynak\r\n'
          '-------------------------------------------------------\r\n'
          'Mozilla Firefox   Mozilla.Firefox    133.0      winget\r\n'
          'VLC media player  VideoLAN.VLC       3.0.21     winget\r\n';
      expect(Winget.parseTable(output), [
        ('Mozilla Firefox', 'Mozilla.Firefox', '133.0'),
        ('VLC media player', 'VideoLAN.VLC', '3.0.21'),
      ]);
      expect(Winget.parseTable('No package found.'), isEmpty);
    });

    test('installs silently by exact id', () {
      const app = PackageInfo(
        id: 'VideoLAN.VLC',
        name: 'VLC',
        kind: PackageKind.app,
      );
      final command = Winget(runner: runner).installCommand(app);
      expect(command.take(5), [
        'winget',
        'install',
        '--id',
        'VideoLAN.VLC',
        '--exact',
      ]);
      expect(command, contains('--silent'));
    });
  });

  group('assistant', () {
    late Directory home;
    late _ScriptedModel model;
    late ProviderContainer container;

    ProviderContainer make({PackageManager? manager}) {
      final local = LocalProvider(homePathOverride: home.path);
      final made = ProviderContainer(
        overrides: [
          localModelServiceProvider.overrideWithValue(model),
          assistantContextProvider.overrideWithValue(
            () async => AssistantContext(
              active: AssistantPanel(provider: local, path: home.path),
              local: local,
              packageManager: () async => manager,
            ),
          ),
          assistantRefreshPanelsProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(made.dispose);
      return made;
    }

    setUp(() {
      home = Directory.systemTemp.createTempSync('fir-assistant-pkg-');
      model = _ScriptedModel();
    });
    tearDown(() => home.deleteSync(recursive: true));

    List<AssistantItem> items() =>
        container.read(assistantControllerProvider).items;

    test('a program is installed only after approval', () async {
      runner.answers['info --json=v2 --cask firefox'] = (
        0,
        _caskJson('firefox', 'Firefox'),
      );
      runner.afterInstall = () =>
          runner.answers['info --json=v2 --cask '
              'firefox'] = (
            0,
            _caskJson('firefox', 'Firefox', installed: true),
          );
      model.replies.add(
        _call(AssistantTools.installPackage, {'name': 'Firefox'}),
      );
      container = make(manager: brew);
      final controller = container.read(assistantControllerProvider.notifier);

      await controller.send('Firefox kur');
      final card = items().last as AssistantProposalItem;
      final proposal = card.proposal as InstallPackageProposal;
      expect(proposal.command, ['brew', 'install', '--cask', 'firefox']);
      expect(runner.calls.where((c) => c.first == 'install'), isEmpty);

      await controller.approve(card.id);

      expect(runner.calls.where((c) => c.first == 'install').single, [
        'install',
        '--cask',
        'firefox',
      ]);
      final done = items().last as AssistantProposalItem;
      expect(done.status, ProposalStatus.done);
      expect(done.output, isNotEmpty);
    });

    test('an install that leaves nothing installed failed', () async {
      runner.answers['info --json=v2 --cask firefox'] = (
        0,
        _caskJson('firefox', 'Firefox'),
      );
      model.replies.add(
        _call(AssistantTools.installPackage, {'name': 'firefox'}),
      );
      container = make(manager: brew);
      final controller = container.read(assistantControllerProvider.notifier);
      await controller.send('firefox kur');
      await controller.approve(items().last.id);
      expect(
        (items().last as AssistantProposalItem).status,
        ProposalStatus.failed,
      );
    });

    test('a name with several matches shows them to choose', () async {
      runner.answers['search --cask vs code'] = (
        0,
        'visual-studio-code\nvisual-studio-code@insiders\n',
      );
      runner.answers['search --formula vs code'] = (0, '');
      runner.answers['info --json=v2 --cask visual-studio-code '
          'visual-studio-code@insiders'] = (
        0,
        jsonEncode({
          'formulae': <Object>[],
          'casks': [
            _cask(_caskJson('visual-studio-code', 'Visual Studio Code')),
            _cask(
              _caskJson(
                'visual-studio-code@insiders',
                'Visual Studio Code Insiders',
              ),
            ),
          ],
        }),
      );
      model.replies
        ..add(_call(AssistantTools.installPackage, {'name': 'vs code'}))
        ..add(const AiReply(text: 'Hangisini kurayım?', toolCalls: []));
      container = make(manager: brew);
      final controller = container.read(assistantControllerProvider.notifier);

      await controller.send('vs code kur');

      final list = items().whereType<AssistantPackageListItem>().single;
      expect(list.info.packages, hasLength(2));
      controller.proposeInstall(
        list.info.manager,
        list.info.packages.first,
        from: list.id,
      );
      final card = items().last as AssistantProposalItem;
      expect(
        (card.proposal as InstallPackageProposal).package.id,
        'visual-studio-code',
      );
    });

    test('refuses installed programs and computers without brew', () async {
      runner.answers['info --json=v2 --formula wget'] = (
        0,
        _formulaJson('wget', installed: true),
      );
      model.replies
        ..add(_call(AssistantTools.installPackage, {'name': 'wget'}))
        ..add(_call(AssistantTools.installPackage, {'name': 'wget'}));
      container = make(manager: brew);
      await container.read(assistantControllerProvider.notifier).send('wget');
      expect(
        (items().last as AssistantRefusalItem).refusal.reason,
        AssistantRefusalReason.alreadyInstalled,
      );

      container = make();
      await container.read(assistantControllerProvider.notifier).send('wget');
      expect(
        (items().last as AssistantRefusalItem).refusal.reason,
        AssistantRefusalReason.noPackageManager,
      );
    });

    test('an install request is offered the program tools', () {
      final names = {
        for (final tool in AssistantTools.forQuestion('VLC programını kur'))
          tool.name,
      };
      expect(names, contains(AssistantTools.installPackage));
      expect(names, contains(AssistantTools.searchPackages));
    });
  });

  test('the real runner closes stdin so prompts cannot wait', () async {
    if (Platform.isWindows) return; // `cat` is a Unix tool.
    final lines = <String>[];
    final code = await const ProcessCommandRunner()
        .stream('cat', const [], onLine: lines.add)
        .timeout(const Duration(seconds: 10));
    expect(code, 0);
    expect(lines, isEmpty);
  });

  test('the real runner kills a cancelled program', () async {
    if (Platform.isWindows) return; // `sleep` is a Unix tool.
    final cancel = CancelToken();
    final run = const ProcessCommandRunner().stream(
      'sleep',
      const ['30'],
      onLine: (_) {},
      cancel: cancel,
    );
    unawaited(
      Future<void>.delayed(const Duration(milliseconds: 300), cancel.cancel),
    );
    expect(await run.timeout(const Duration(seconds: 10)), isNot(0));
  });
}
