import 'dart:async';
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_backend.dart';
import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/ai_permissions.dart';
import 'package:fir_file_manager/core/ai/ai_service.dart';
import 'package:fir_file_manager/core/ai/custom_service.dart';
import 'package:fir_file_manager/core/ai/custom_service_store.dart';
import 'package:fir_file_manager/core/ai/internet_backend.dart';
import 'package:fir_file_manager/core/ai/llama_server.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:fir_file_manager/core/platform/mole.dart';
import 'package:fir_file_manager/core/platform/package_manager.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/theme/app_theme.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_panel.dart';
import 'package:fir_file_manager/features/assistant/model_setup_controller.dart';
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/features/connections/connection_repository.dart';
import 'package:fir_file_manager/core/ai/model_download.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _AssistantOn extends Settings {
  @override
  SettingsState build() => const SettingsState(
    loaded: true,
    verifyCopies: false,
    assistantEnabled: true,
    locale: Locale('tr'),
  );
}

class _CloudModel extends Settings {
  @override
  SettingsState build() => const SettingsState(
    loaded: true,
    verifyCopies: false,
    assistantEnabled: true,
    locale: Locale('tr'),
    aiModel: AiModelChoice(AiService.ollamaCloud, 'big:cloud'),
  );
}

class _NoServices extends CustomServices {
  @override
  Future<List<CustomService>> build() async => const [];
}

/// Questions may be sent; actions are not allowed yet.
class _DataOnly extends AiPermissions {
  @override
  Future<Map<String, AiPermission>> build() async => {
    const InternetSource.ollamaCloud('').scope: const AiPermission(
      label: 'Ollama',
    ),
  };
}

class _ScriptedModel extends LocalModelService {
  _ScriptedModel()
    : super(
        config: () async =>
            const LlamaServerConfig(serverPath: '', modelPath: ''),
      );

  final List<AiReply> replies = [];

  /// When set, the model thinks until this completes.
  Completer<AiReply>? thinking;
  int cancels = 0;

  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
    bool thinking = false,
  }) => this.thinking?.future ?? Future.value(replies.removeAt(0));

  @override
  void cancel() => cancels++;
}

/// Connections in memory; records what the form saved.
class _MemoryConnections extends ConnectionRepository {
  final added = <(ConnectionProfile, String?)>[];

  @override
  List<ConnectionProfile> build() => [];

  @override
  Future<void> get loaded async {}

  @override
  Future<void> addConnection(
    ConnectionProfile connection, {
    String? password,
    String? privateKey,
    String? clientId,
    String? clientSecret,
  }) async {
    added.add((connection, password));
    state = [...state, connection];
  }
}

class _ShellIntent extends Intent {
  const _ShellIntent(this.name);

  final String name;
}

/// Two players to choose from; installing one marks it installed.
class _FakePackages implements PackageManager {
  final installed = <String>{};

  @override
  String get name => 'Homebrew';

  @override
  List<String> installCommand(PackageInfo package) => [
    'brew',
    'install',
    '--cask',
    package.id,
  ];

  PackageInfo _package(String id, String name) => PackageInfo(
    id: id,
    name: name,
    kind: PackageKind.app,
    description: 'Media player',
    installed: installed.contains(id),
  );

  @override
  Future<PackageInfo?> info(String id) async => switch (id) {
    'vlc' => _package('vlc', 'VLC media player'),
    'iina' => _package('iina', 'IINA'),
    _ => null,
  };

  @override
  Future<List<PackageInfo>> search(String query, {int limit = 8}) async => [
    _package('vlc', 'VLC media player'),
    _package('iina', 'IINA'),
  ];

  @override
  Future<void> install(
    PackageInfo package, {
    required void Function(String line) onLine,
    CancelToken? cancel,
  }) async {
    onLine('==> Installing ${package.id}');
    installed.add(package.id);
  }
}

/// `mo clean --dry-run` that finds one cache.
class _MoleRunner implements CommandRunner {
  @override
  Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    Map<String, String>? environment,
  }) async => ProcessResult(0, 0, '[]', '');

  @override
  Future<int> stream(
    String executable,
    List<String> arguments, {
    required void Function(String line) onLine,
    Map<String, String>? environment,
    CancelToken? cancel,
    String? input,
  }) async {
    [
      '➤ Browsers',
      '  → Chrome cache · 796.3MB dry',
      'Potential space: 796.3MB | Items: 1 | Categories: 1',
    ].forEach(onLine);
    return 0;
  }
}

/// The planner checks paths on real files, outside the fake clock; wait for
/// its card instead of a fixed time.
Future<void> waitForText(WidgetTester tester, String text) async {
  for (var i = 0; i < 50 && find.text(text).evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late Directory home;
  late _ScriptedModel model;
  late _MemoryConnections connections;
  late _FakePackages packages;

  setUp(() {
    home = Directory.systemTemp.createTempSync('fir-assistant-panel-');
    Directory('${home.path}/Desktop').createSync();
    Directory('${home.path}/Documents').createSync();
    File('${home.path}/Desktop/rapor.pdf').writeAsStringSync('pdf');
    model = _ScriptedModel();
    connections = _MemoryConnections();
    packages = _FakePackages();
  });

  tearDown(() => home.deleteSync(recursive: true));

  /// The panel inside shortcuts like the shell's, which count what fires.
  Future<List<String>> pumpPanel(
    WidgetTester tester, {
    bool cloud = false,
    bool ownModel = true,
  }) async {
    final fired = <String>[];
    final local = LocalProvider(homePathOverride: home.path);
    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(
          cloud ? _CloudModel.new : _AssistantOn.new,
        ),
        if (cloud) ...[
          aiBackendProvider.overrideWithValue(model),
          aiPermissionsProvider.overrideWith(_DataOnly.new),
        ],
        localModelServiceProvider.overrideWithValue(model),
        assistantContextProvider.overrideWithValue(
          () async => AssistantContext(
            active: AssistantPanel(provider: local, path: home.path),
            local: local,
            packageManager: () async => packages,
            mole: () => Mole('/mo', runner: _MoleRunner()),
          ),
        ),
        assistantRefreshPanelsProvider.overrideWithValue(() async {}),
        connectionRepositoryProvider.overrideWith(() => connections),
        if (!ownModel) ...[
          serviceModelsProvider.overrideWith(
            (ref, service) async =>
                const ServiceModels.none(ServiceState.closed),
          ),
          customServicesProvider.overrideWith(_NoServices.new),
        ],
        // The model is in place; its download is tested elsewhere.
        modelSetupEnvironmentProvider.overrideWithValue(
          ModelSetupEnvironment(
            source: defaultModelSource,
            folder: (_) async => home,
            resolveModel: (_, _) async =>
                ownModel ? '${home.path}/Desktop/rapor.pdf' : '/nowhere',
            downloader: ModelDownloader(),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.read(assistantControllerProvider.notifier).toggle();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          locale: const Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Shortcuts(
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.delete): _ShellIntent('del'),
              SingleActivator(LogicalKeyboardKey.f5): _ShellIntent('f5'),
              SingleActivator(LogicalKeyboardKey.tab): _ShellIntent('tab'),
              SingleActivator(LogicalKeyboardKey.keyA, control: true):
                  _ShellIntent('selectAll'),
            },
            child: Actions(
              actions: {
                _ShellIntent: CallbackAction<_ShellIntent>(
                  onInvoke: (intent) {
                    fired.add(intent.name);
                    return null;
                  },
                ),
              },
              child: const Scaffold(
                body: Row(children: [Spacer(), AssistantSidePanel()]),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return fired;
  }

  testWidgets('the panel names the model and where questions go', (
    tester,
  ) async {
    await pumpPanel(tester);
    expect(
      find.text('Uygulamanın kendi modeli · bu bilgisayarda'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await pumpPanel(tester, cloud: true);
    expect(find.text('Ollama · internet · big:cloud'), findsOneWidget);
  });

  testWidgets('without a model the panel offers to choose one', (tester) async {
    await pumpPanel(tester, ownModel: false);
    expect(find.text('Model seçilmedi'), findsNWidgets(2));
    expect(find.textContaining('Üç yoldan biri yeter'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('assistant-panel-add-service')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a model on the internet asks before it may act', (tester) async {
    await pumpPanel(tester, cloud: true);
    final field = find.byKey(const ValueKey('assistant-question'));
    model.replies.add(
      const AiReply(
        text: '',
        toolCalls: [
          AiToolCall(
            id: 'c',
            name: 'copy_items',
            arguments: {
              'sources': ['Masaüstü/rapor.pdf'],
              'destination': 'Belgeler',
            },
          ),
        ],
      ),
    );
    await tester.enterText(field, 'raporu belgelere kopyala');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('Bu hizmet için hep'), findsOneWidget);
    expect(find.text('Hayır'), findsOneWidget);
    expect(model.replies, hasLength(1));

    await tester.tap(find.text('Yalnızca bu kez'));
    await tester.pump();
    await waitForText(tester, 'Onayla');

    // The card above may have scrolled out of view.
    expect(
      find.textContaining('yalnızca bu soruda', skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Onayla'), findsOneWidget);
    expect(File('${home.path}/Documents/rapor.pdf').existsSync(), isFalse);
  });

  testWidgets('typing in the question never fires the shell shortcuts', (
    tester,
  ) async {
    final fired = await pumpPanel(tester);
    final field = find.byKey(const ValueKey('assistant-question'));
    await tester.tap(field);
    await tester.enterText(field, 'abc');

    for (final key in [
      LogicalKeyboardKey.delete,
      LogicalKeyboardKey.f5,
      LogicalKeyboardKey.tab,
    ]) {
      await tester.sendKeyEvent(key);
    }
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pump();

    expect(fired, isEmpty);
  });

  testWidgets('a question that takes long can be stopped', (tester) async {
    model.thinking = Completer<AiReply>();
    await pumpPanel(tester);

    await tester.enterText(
      find.byKey(const ValueKey('assistant-question')),
      'Projeleri zip le',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump();
    expect(find.text('Düşünüyor…'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('assistant-stop')));
    await tester.pump();

    expect(model.cancels, 1);
    expect(find.text('Durduruldu.'), findsOneWidget);
    expect(find.text('Düşünüyor…'), findsNothing);
    expect(find.byKey(const ValueKey('assistant-stop')), findsNothing);
    model.thinking!.complete(const AiReply(text: 'geç cevap', toolCalls: []));
    await tester.pump();
    expect(find.text('geç cevap'), findsNothing);
  });

  testWidgets('a refusal says why and what to do instead', (tester) async {
    model.replies.add(
      const AiReply(
        text: '',
        toolCalls: [
          AiToolCall(
            id: 'c',
            name: 'copy_items',
            arguments: {
              'sources': ['Masaüstü/rapr.pdf'],
              'destination': 'Belgeler',
            },
          ),
        ],
      ),
    );
    await pumpPanel(tester);

    await tester.enterText(
      find.byKey(const ValueKey('assistant-question')),
      'rapr.pdf yi belgelere kopyala',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    // Looking for close names reads real folders; let it finish.
    for (var i = 0; i < 100; i++) {
      if (find.textContaining('Bulunamadı').evaluate().isNotEmpty) break;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Bulunamadı: Masaüstü/rapr.pdf'), findsOneWidget);
    expect(
      find.text('Bunu mu demek istedin: ~/Desktop/rapor.pdf'),
      findsOneWidget,
    );
    expect(find.textContaining('“panel 1”, “panel 2”'), findsOneWidget);
  });

  testWidgets('a proposal shows the full paths and runs only on approval', (
    tester,
  ) async {
    model.replies.add(
      const AiReply(
        text: '',
        toolCalls: [
          AiToolCall(
            id: 'c',
            name: 'copy_items',
            arguments: {
              'sources': ['Masaüstü/rapor.pdf'],
              'destination': 'Belgeler',
            },
          ),
        ],
      ),
    );
    await pumpPanel(tester);

    await tester.enterText(
      find.byKey(const ValueKey('assistant-question')),
      'raporu belgelere kopyala',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await waitForText(tester, 'Onayla');
    await tester.pumpAndSettle();

    expect(find.text('${home.path}/Desktop/rapor.pdf'), findsOneWidget);
    expect(find.text('${home.path}/Documents'), findsOneWidget);
    expect(File('${home.path}/Documents/rapor.pdf').existsSync(), isFalse);

    await tester.tap(find.text('Onayla'));
    // The copy runs on real files; let it finish outside the fake clock.
    for (var i = 0; i < 50 && find.text('Tamamlandı').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      // The operation engine's own timers run on the test clock.
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(File('${home.path}/Documents/rapor.pdf').existsSync(), isTrue);
    expect(find.text('Tamamlandı'), findsOneWidget);
  });

  testWidgets('a copied folder can become a saved job request', (tester) async {
    Directory('${home.path}/Desktop/Fotolar').createSync();
    model.replies.add(
      const AiReply(
        text: '',
        toolCalls: [
          AiToolCall(
            id: 'c',
            name: 'copy_items',
            arguments: {
              'sources': ['Masaüstü/Fotolar'],
              'destination': 'Belgeler',
            },
          ),
        ],
      ),
    );
    await pumpPanel(tester);
    final field = find.byKey(const ValueKey('assistant-question'));
    await tester.enterText(field, 'fotoları belgelere kopyala');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await waitForText(tester, 'Onayla');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Onayla'));
    for (var i = 0; i < 50 && find.text('Tamamlandı').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    await tester.tap(find.byKey(const ValueKey('assistant-make-job')));
    await tester.pump();
    await tester.pump();

    final text = tester.widget<TextField>(field).controller!.text;
    expect(text, contains('${home.path}/Desktop/Fotolar'));
    expect(text, contains('${home.path}/Documents/Fotolar'));
    expect(text, contains('kayıtlı iş'));
  });

  testWidgets(
    'a connection draft opens the form; the user types the password',
    (tester) async {
      model.replies.add(
        const AiReply(
          text: '',
          toolCalls: [
            AiToolCall(
              id: 'c',
              name: 'prepare_connection',
              arguments: {
                'type': 'smb',
                'address': 'smb://nas.local/belgeler',
                'username': 'melih',
              },
            ),
          ],
        ),
      );
      await pumpPanel(tester);
      await tester.enterText(
        find.byKey(const ValueKey('assistant-question')),
        'nas.local deki belgeler paylaşımına bağlan',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Yeni bağlantı'), findsOneWidget);
      expect(find.text('/belgeler'), findsOneWidget);
      expect(connections.added, isEmpty);

      await tester.tap(find.byKey(const ValueKey('assistant-open-form')));
      await tester.pumpAndSettle();
      final fields = tester
          .widgetList<TextField>(find.byType(TextField))
          .map((field) => field.controller?.text)
          .toList();
      expect(fields, containsAll(['nas.local', '445', 'melih']));

      final password = find.byWidgetPredicate(
        (widget) => widget is TextField && widget.obscureText,
      );
      await tester.enterText(password, 'gizli');
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();

      final (saved, secret) = connections.added.single;
      expect(
        (saved.type, saved.host, saved.username, saved.defaultPath),
        (ConnectionType.smb, 'nas.local', 'melih', '/belgeler'),
      );
      expect(secret, 'gizli');
      expect(find.textContaining('Bağlantı kaydedildi'), findsOneWidget);
    },
  );

  testWidgets('a disk analysis shows its biggest items in the panel', (
    tester,
  ) async {
    File(
      '${home.path}/Documents/buyuk.bin',
    ).writeAsBytesSync(List.filled(4096, 0));
    model.replies.add(
      const AiReply(
        text: '',
        toolCalls: [AiToolCall(id: 'c', name: 'analyze_disk', arguments: {})],
      ),
    );
    await pumpPanel(tester);
    await tester.enterText(
      find.byKey(const ValueKey('assistant-question')),
      'yerim neyle dolu',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    for (
      var i = 0;
      i < 50 && find.text('En büyük öğeler').evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('Disk analizi'), findsOneWidget);
    expect(find.text('En büyük öğeler'), findsOneWidget);
    expect(find.text('Documents'), findsOneWidget);
    expect(find.text('buyuk.bin'), findsOneWidget);
  });

  testWidgets('a program chosen from a search installs after approval', (
    tester,
  ) async {
    model.replies
      ..add(
        const AiReply(
          text: '',
          toolCalls: [
            AiToolCall(
              id: 'c',
              name: 'search_programs',
              arguments: {'query': 'video player'},
            ),
          ],
        ),
      )
      ..add(const AiReply(text: 'Birini seç.', toolCalls: []));
    await pumpPanel(tester);
    await tester.enterText(
      find.byKey(const ValueKey('assistant-question')),
      'video oynatıcı program öner',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('“video player” için programlar'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('package-install-iina')));
    await tester.pumpAndSettle();
    expect(find.text('Program kur'), findsOneWidget);
    expect(find.text('brew install --cask iina'), findsOneWidget);
    expect(packages.installed, isEmpty);

    await tester.tap(find.text('Onayla'));
    await tester.pumpAndSettle();

    expect(packages.installed, {'iina'});
    expect(find.text('Kuruldu.'), findsOneWidget);
  });

  testWidgets('a cleanup scan shows what it found and asks to clean', (
    tester,
  ) async {
    model.replies.add(
      const AiReply(
        text: '',
        toolCalls: [AiToolCall(id: 'c', name: 'clean_up', arguments: {})],
      ),
    );
    await pumpPanel(tester);
    await tester.enterText(
      find.byKey(const ValueKey('assistant-question')),
      'önbellekleri temizle',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(find.text('Temizlik taraması'), findsOneWidget);
    expect(find.text('Yaklaşık 796.3MB yer açılabilir'), findsOneWidget);
    expect(find.text('Chrome cache: 796.3MB'), findsOneWidget);
    expect(find.text('Temizle'), findsOneWidget);
    expect(find.text('Onayla'), findsOneWidget);
  });
}
