// The whole assistant path with the real model: a Turkish request, the
// model's tool call, the planner's checks and the operation engine.
// Opt-in: set FIR_AI_MODEL to a GGUF file.
import 'dart:io';

import 'package:fir_file_manager/core/platform/mole.dart';
import 'package:fir_file_manager/core/platform/package_manager.dart';
import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_error_report.dart';
import 'package:fir_file_manager/features/assistant/assistant_executor.dart';
import 'package:fir_file_manager/features/assistant/assistant_planner.dart';
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
import 'package:fir_file_manager/features/assistant/assistant_file_search.dart';
import 'package:fir_file_manager/features/assistant/assistant_settings.dart';
import 'package:fir_file_manager/core/theme/app_theme.dart';
import 'package:fir_file_manager/features/file_operations/sync_job_models.dart';
import 'package:fir_file_manager/features/file_operations/sync_models.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

class _NoVerification extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: false);
}

void main() {
  test(
    'Turkish requests become checked operations and run',
    () async {
      final home = Directory.systemTemp.createTempSync('fir-assistant-live-');
      addTearDown(() => home.deleteSync(recursive: true));
      for (final folder in ['Desktop', 'Documents', 'Projeler']) {
        Directory('${home.path}/$folder').createSync();
      }
      File('${home.path}/Desktop/rapor.pdf').writeAsStringSync('pdf');
      File('${home.path}/Projeler/notlar.txt').writeAsStringSync('not');
      final local = LocalProvider(homePathOverride: home.path);
      final context = AssistantContext(
        active: AssistantPanel(provider: local, path: '${home.path}/Projeler'),
        local: local,
      );
      final service = LocalModelService(
        config: () => defaultLocalModelConfig(),
      );
      addTearDown(service.stop);
      final container = ProviderContainer(
        overrides: [settingsProvider.overrideWith(_NoVerification.new)],
      );
      addTearDown(container.dispose);
      final executor = AssistantExecutor(
        container.read(fileOperationsServiceProvider.notifier),
      );

      Future<AssistantPlan> ask(String request) async {
        final reply = await service.chat([
          const AiMessage.system(AssistantTools.systemPrompt),
          AiMessage.user(request),
        ], tools: AssistantTools.forQuestion(request));
        // ignore: avoid_print
        print(
          'LIVE "$request" -> ${[for (final c in reply.toolCalls) '${c.name} ${c.arguments}']} ${reply.text}',
        );
        expect(reply.toolCalls, hasLength(1), reason: reply.text);
        return AssistantPlanner(context).plan(reply.toolCalls.single);
      }

      final copy = await ask(
        'Masaüstündeki rapor.pdf dosyasını Belgeler klasörüne kopyala',
      );
      final rename = await ask(
        'notlar.txt dosyasının adını toplanti-notlari.txt yap',
      );
      final folder = await ask('Belgeler içinde 2027 diye bir klasör aç');
      final missing = await ask('yok.txt dosyasını Belgeler klasörüne taşı');

      for (final plan in [copy, rename, folder]) {
        expect(plan, isA<AssistantProposal>(), reason: '$plan');
        await executor.run(plan as FileOperationProposal);
      }
      expect(File('${home.path}/Documents/rapor.pdf').existsSync(), isTrue);
      expect(
        File('${home.path}/Projeler/toplanti-notlari.txt').existsSync(),
        isTrue,
      );
      expect(Directory('${home.path}/Documents/2027').existsSync(), isTrue);
      expect(
        (missing as AssistantRefusal).reason,
        AssistantRefusalReason.notFound,
      );
    },
    skip: Platform.environment['FIR_AI_MODEL'] == null
        ? 'FIR_AI_MODEL is not set; the live model test is opt-in'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'errors are explained in Turkish without starting operations',
    () async {
      final service = LocalModelService(
        config: () => defaultLocalModelConfig(),
      );
      addTearDown(service.stop);
      const reports = [
        AssistantErrorReport(
          message: 'HTTP 423 Locked: /dav/Belgeler/rapor.docx',
          operation: 'copy',
          source: 'Yerel',
          target: 'WebDAV nas',
        ),
        AssistantErrorReport(
          message:
              'SocketException: Connection timed out (OS Error: Operation '
              'timed out, errno = 60), address = 192.168.1.20, port = 445',
          operation: 'copy',
          source: 'SMB ofis',
          target: 'Yerel',
        ),
        AssistantErrorReport(
          message: 'Permission denied: /Volumes/arsiv/yedek',
          operation: 'move',
        ),
        AssistantErrorReport(
          message: 'No space left on device (errno = 28)',
          operation: 'unzip',
        ),
      ];
      for (final report in reports) {
        final watch = Stopwatch()..start();
        final reply = await service.chat([
          const AiMessage.system(AssistantTools.explainPrompt),
          AiMessage.user(report.toPrompt()),
        ]);
        final answer = plainModelText(reply.text);
        // ignore: avoid_print
        print(
          'LIVE ${watch.elapsedMilliseconds} ms "${report.message}"\n$answer\n',
        );
        expect(reply.toolCalls, isEmpty);
        expect(answer, isNotEmpty);
        expect(answer.split(RegExp(r'\s+')).length, lessThan(200));
      }
    },
    skip: Platform.environment['FIR_AI_MODEL'] == null
        ? 'FIR_AI_MODEL is not set; the live model test is opt-in'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'Turkish repeat and schedule requests become checked job proposals',
    () async {
      final home = Directory.systemTemp.createTempSync('fir-assistant-jobs-');
      addTearDown(() => home.deleteSync(recursive: true));
      for (final folder in ['Pictures', 'Documents', 'Yedek']) {
        Directory('${home.path}/$folder').createSync();
      }
      final local = LocalProvider(homePathOverride: home.path);
      final job = SyncJob(
        id: 'j1',
        name: 'Fotoğraf yedeği',
        source: SyncEndpoint(
          providerId: 'local',
          path: '${home.path}/Pictures',
          displayName: 'Yerel',
        ),
        destination: SyncEndpoint(
          providerId: 'local',
          path: '${home.path}/Yedek',
          displayName: 'Yerel',
        ),
        selectionPolicy: const SyncSelectionPolicy(),
        includedPaths: const {},
        excludedPaths: const {},
        schedule: const SyncSchedule(type: SyncScheduleType.daily, hour: 2),
        enabled: true,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      final context = AssistantContext(
        active: AssistantPanel(provider: local, path: home.path),
        local: local,
        syncJobs: [job],
      );
      final service = LocalModelService(
        config: () => defaultLocalModelConfig(),
      );
      addTearDown(service.stop);
      final now = DateTime(2026, 12, 17, 15);

      Future<AssistantPlan?> ask(String request) async {
        final watch = Stopwatch()..start();
        final reply = await service.chat([
          AiMessage.system(AssistantTools.systemPromptFor(now)),
          AiMessage.user(request),
        ], tools: AssistantTools.forQuestion(request));
        // ignore: avoid_print
        print(
          'LIVE ${watch.elapsedMilliseconds} ms "$request" -> '
          '${[for (final c in reply.toolCalls) '${c.name} ${c.arguments}']} '
          '${reply.text}',
        );
        if (reply.toolCalls.isEmpty) return null;
        return AssistantPlanner(
          context,
          now: () => now,
        ).plan(reply.toolCalls.first);
      }

      final nightly = await ask(
        'Resimler klasörünü her gece saat 2de Belgeler klasörüne yedekle',
      );
      final weekly = await ask(
        'Belgeler klasörünü her cuma ve pazar 21:30da Yedek klasörüne eşitle',
      );
      final once = await ask(
        'Yarın akşam 18:00de Resimler klasörünü bir kez Yedek klasörüne kopyalayan iş kur',
      );
      final list = await ask('Kayıtlı işlerimi göster');
      final run = await ask('Fotoğraf yedeği işini şimdi çalıştır');
      final report = await ask('Son yedeklemenin raporunu göster');
      // ignore: avoid_print
      print('PLANS $nightly $weekly $once $list $run $report');

      // The model may list the jobs before saving; the controller then
      // gives it another turn (see "a model that looks first").
      if (nightly is SaveSyncJobProposal) {
        expect(nightly.sourcePath, '${home.path}/Pictures');
        expect(nightly.destinationPath, '${home.path}/Documents');
        expect(
          (nightly.schedule.type, nightly.schedule.hour),
          (SyncScheduleType.daily, 2),
        );
      } else {
        expect(nightly, isA<SyncJobListInfo>());
      }
      final second = weekly! as SaveSyncJobProposal;
      expect(second.schedule.weekdays, {DateTime.friday, DateTime.sunday});
      expect((second.schedule.hour, second.schedule.minute), (21, 30));
      final third = once! as SaveSyncJobProposal;
      expect(third.schedule.onceAt, DateTime(2026, 12, 18, 18));
      expect(list, isA<SyncJobListInfo>());
      expect((run! as RunSyncJobProposal).job.id, 'j1');
      expect(report, isA<SyncReportInfo>());
    },
    skip: Platform.environment['FIR_AI_MODEL'] == null
        ? 'FIR_AI_MODEL is not set; the live model test is opt-in'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'Turkish connection requests become drafts without a password',
    () async {
      final home = Directory.systemTemp.createTempSync('fir-assistant-conn-');
      addTearDown(() => home.deleteSync(recursive: true));
      final local = LocalProvider(homePathOverride: home.path);
      final context = AssistantContext(
        active: AssistantPanel(provider: local, path: home.path),
        local: local,
      );
      final service = LocalModelService(
        config: () => defaultLocalModelConfig(),
      );
      addTearDown(service.stop);
      final now = DateTime(2026, 12, 17, 15);

      Future<AssistantPlan?> ask(String request) async {
        final watch = Stopwatch()..start();
        final reply = await service.chat([
          AiMessage.system(AssistantTools.systemPromptFor(now)),
          AiMessage.user(request),
        ], tools: AssistantTools.forQuestion(request));
        // ignore: avoid_print
        print(
          'LIVE ${watch.elapsedMilliseconds} ms "$request" -> '
          '${[for (final c in reply.toolCalls) '${c.name} ${c.arguments}']} '
          '${reply.text}',
        );
        if (reply.toolCalls.isEmpty) return null;
        return AssistantPlanner(
          context,
          now: () => now,
        ).plan(reply.toolCalls.first);
      }

      final smb = await ask(
        '192.168.1.20 adresindeki NAS cihazımın Belgeler paylaşımına melih '
        'kullanıcısıyla bağlanmak istiyorum',
      );
      final sftp = await ask(
        'sunucu.ornek.com da 2222 portunda çalışan ssh sunucusunu ekle, '
        'kullanıcı adım admin',
      );
      final webdav = await ask(
        'https://bulut.ornek.com/remote.php/dav adresli webdav ekle',
      );
      final drive = await ask('Google Drive hesabımı bağla');
      final scan = await ask(
        'NAS ın adresini bilmiyorum, ağdaki sunucuları bulabilir misin',
      );
      final list = await ask('Kayıtlı bağlantılarımı göster');

      final first = (smb! as ConnectionDraftProposal).draft;
      expect(
        (first.type, first.host, first.username),
        (ConnectionType.smb, '192.168.1.20', 'melih'),
      );
      expect(first.defaultPath.toLowerCase(), contains('belgeler'));
      final second = (sftp! as ConnectionDraftProposal).draft;
      expect(
        (second.type, second.host, second.port, second.username),
        (ConnectionType.sftp, 'sunucu.ornek.com', 2222, 'admin'),
      );
      final third = (webdav! as ConnectionDraftProposal).draft;
      expect(
        (third.type, third.host, third.defaultPath),
        (ConnectionType.webdav, 'bulut.ornek.com', '/remote.php/dav'),
      );
      expect(
        (drive! as ConnectionDraftProposal).draft.type,
        ConnectionType.gdrive,
      );
      expect(scan, isA<ScanNetworkProposal>());
      expect(list, isA<ConnectionListInfo>());
    },
    skip: Platform.environment['FIR_AI_MODEL'] == null
        ? 'FIR_AI_MODEL is not set; the live model test is opt-in'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'a model that looks first still ends with the job card',
    () async {
      final home = Directory.systemTemp.createTempSync('fir-assistant-loop-');
      addTearDown(() => home.deleteSync(recursive: true));
      for (final folder in ['Pictures', 'Documents']) {
        Directory('${home.path}/$folder').createSync();
      }
      final local = LocalProvider(homePathOverride: home.path);
      final service = LocalModelService(
        config: () => defaultLocalModelConfig(),
      );
      addTearDown(service.stop);
      final container = ProviderContainer(
        overrides: [
          localModelServiceProvider.overrideWithValue(service),
          assistantContextProvider.overrideWithValue(
            () async => AssistantContext(
              active: AssistantPanel(provider: local, path: home.path),
              local: local,
            ),
          ),
          assistantRefreshPanelsProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(assistantControllerProvider.notifier);
      List<AssistantItem> items() =>
          container.read(assistantControllerProvider).items;

      final results = <String, List<AssistantItem>>{};
      for (final request in [
        'Resimler klasörünü her gece saat 2de Belgeler klasörüne yedekle',
        'Kayıtlı işlerimi göster',
        'Kayıtlı bağlantılarımı göster',
      ]) {
        controller.clear();
        final watch = Stopwatch()..start();
        await controller.send(request);
        results[request] = items().skip(1).toList();
        // ignore: avoid_print
        print(
          'LOOP ${watch.elapsedMilliseconds} ms "$request" -> '
          '${[for (final item in results[request]!) item is AssistantReplyItem ? 'text: ${item.text}' : item.runtimeType]}',
        );
      }

      final nightly = results.values.first
          .whereType<AssistantProposalItem>()
          .single
          .proposal;
      expect((nightly as SaveSyncJobProposal).schedule.hour, 2);
      expect(results.values.elementAt(1).first, isA<AssistantJobListItem>());
      expect(results.values.last.first, isA<AssistantConnectionListItem>());
    },
    skip: Platform.environment['FIR_AI_MODEL'] == null
        ? 'FIR_AI_MODEL is not set; the live model test is opt-in'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'Turkish setting requests become setting cards',
    () async {
      final home = Directory.systemTemp.createTempSync('fir-assistant-set-');
      addTearDown(() => home.deleteSync(recursive: true));
      final local = LocalProvider(homePathOverride: home.path);
      final context = AssistantContext(
        active: AssistantPanel(provider: local, path: home.path),
        local: local,
        settings: const SettingsState(loaded: true, locale: Locale('tr')),
      );
      final service = LocalModelService(
        config: () => defaultLocalModelConfig(),
      );
      addTearDown(service.stop);
      final now = DateTime(2026, 12, 17, 15);

      Future<SettingChange?> ask(String request) async {
        final watch = Stopwatch()..start();
        final reply = await service.chat([
          AiMessage.system(AssistantTools.systemPromptFor(now)),
          AiMessage.user(request),
        ], tools: AssistantTools.forQuestion(request));
        final plan = reply.toolCalls.isEmpty
            ? null
            : await AssistantPlanner(
                context,
                now: () => now,
              ).plan(reply.toolCalls.first);
        // ignore: avoid_print
        print(
          'LIVE ${watch.elapsedMilliseconds} ms "$request" -> '
          '${[for (final c in reply.toolCalls) '${c.name} ${c.arguments}']} '
          '$plan ${reply.text}',
        );
        return plan is SettingProposal ? plan.change : null;
      }

      final dark = await ask('Koyu temaya geç');
      final hidden = await ask('Gizli dosyaları da göster');
      final font = await ask('Dosya listesindeki yazılar küçük, 16 yap');
      final sort = await ask('Dosyaları tarihe göre sırala');
      final english = await ask('Uygulamanın dilini İngilizce yap');

      expect(dark?.value, AppThemeMode.dark);
      expect(hidden?.value, isTrue);
      expect(
        (font?.setting, font?.value),
        (AssistantSetting.panelFontSize, 16.0),
      );
      expect(sort?.value, 'date');
      expect(english?.value, 'en');
    },
    skip: Platform.environment['FIR_AI_MODEL'] == null
        ? 'FIR_AI_MODEL is not set; the live model test is opt-in'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'Turkish search and analysis requests become checked tasks',
    () async {
      final home = Directory.systemTemp.createTempSync('fir-assistant-find-');
      addTearDown(() => home.deleteSync(recursive: true));
      for (final folder in ['Documents', 'Pictures', 'Downloads']) {
        Directory('${home.path}/$folder').createSync();
      }
      final local = LocalProvider(homePathOverride: home.path);
      final context = AssistantContext(
        active: AssistantPanel(provider: local, path: home.path),
        local: local,
      );
      final service = LocalModelService(
        config: () => defaultLocalModelConfig(),
      );
      addTearDown(service.stop);
      final now = DateTime(2026, 12, 17, 15);

      Future<AssistantPlan?> ask(String request) async {
        final watch = Stopwatch()..start();
        final reply = await service.chat([
          AiMessage.system(AssistantTools.systemPromptFor(now)),
          AiMessage.user(request),
        ], tools: AssistantTools.forQuestion(request));
        final plan = reply.toolCalls.isEmpty
            ? null
            : await AssistantPlanner(
                context,
                now: () => now,
              ).plan(reply.toolCalls.first);
        // ignore: avoid_print
        print(
          'LIVE ${watch.elapsedMilliseconds} ms "$request" -> '
          '${[for (final c in reply.toolCalls) '${c.name} ${c.arguments}']} '
          '$plan ${reply.text}',
        );
        return plan;
      }

      final pdf = await ask('Belgeler klasöründeki PDF dosyalarını bul');
      final big = await ask(
        'İndirilenler de 500 MB tan büyük dosyalar hangileri',
      );
      final week = await ask('Geçen hafta değiştirdiğim fotoğrafları bul');
      final named = await ask('adında fatura geçen dosyaları ara');
      final disk = await ask('Diskimde yer kalmadı, ne kaplıyor bak');
      final folder = await ask('Resimler klasörü neden bu kadar büyük');

      final first = pdf! as FileSearchTask;
      expect(first.root, '${home.path}/Documents');
      expect(first.query.name?.toLowerCase(), contains('pdf'));
      final second = big! as FileSearchTask;
      expect(second.root, '${home.path}/Downloads');
      expect(second.query.minBytes, 500 * 1024 * 1024);
      final third = week! as FileSearchTask;
      expect(third.query.kind, FileKind.image);
      expect(third.query.modifiedAfter, now.subtract(const Duration(days: 7)));
      expect(
        (named! as FileSearchTask).query.name?.toLowerCase(),
        contains('fatura'),
      );
      expect(disk, isA<DiskAnalysisTask>());
      expect((folder! as DiskAnalysisTask).root, '${home.path}/Pictures');
    },
    skip: Platform.environment['FIR_AI_MODEL'] == null
        ? 'FIR_AI_MODEL is not set; the live model test is opt-in'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'Turkish install requests become checked install cards',
    () async {
      final manager = await findPackageManager();
      if (manager == null) {
        markTestSkipped('no Homebrew or winget on this computer');
        return;
      }
      final home = Directory.systemTemp.createTempSync('fir-assistant-pkg-');
      addTearDown(() => home.deleteSync(recursive: true));
      final local = LocalProvider(homePathOverride: home.path);
      final context = AssistantContext(
        active: AssistantPanel(provider: local, path: home.path),
        local: local,
        packageManager: () async => manager,
      );
      final service = LocalModelService(
        config: () => defaultLocalModelConfig(),
      );
      addTearDown(service.stop);
      final now = DateTime(2026, 12, 17, 15);

      // Only searches and lookups run; nothing is installed.
      Future<AssistantPlan?> ask(String request) async {
        final watch = Stopwatch()..start();
        final reply = await service.chat([
          AiMessage.system(AssistantTools.systemPromptFor(now)),
          AiMessage.user(request),
        ], tools: AssistantTools.forQuestion(request));
        final plan = reply.toolCalls.isEmpty
            ? null
            : await AssistantPlanner(
                context,
                now: () => now,
              ).plan(reply.toolCalls.first);
        final shown = switch (plan) {
          InstallPackageProposal(:final command) => command.join(' '),
          PackageListInfo(:final packages) => '${packages.map((p) => p.id)}',
          AssistantRefusal(:final reason, :final detail) => '$reason $detail',
          _ => '$plan',
        };
        // ignore: avoid_print
        print(
          'LIVE ${watch.elapsedMilliseconds} ms "$request" -> '
          '${[for (final c in reply.toolCalls) '${c.name} ${c.arguments}']} '
          '$shown ${reply.text}',
        );
        return plan;
      }

      final firefox = await ask("Firefox'u kur");
      final code = await ask('Visual Studio Code yükler misin');
      final htop = await ask('htop programını kur');
      final pdf = await ask(
        'PDF düzenlemek için hangi programları kurabilirim',
      );

      expect(
        (firefox! as InstallPackageProposal).package.id,
        startsWith('firefox'),
      );
      final vsCode = code!;
      expect(
        vsCode is AssistantRefusal &&
                vsCode.reason == AssistantRefusalReason.alreadyInstalled ||
            vsCode is InstallPackageProposal ||
            vsCode is PackageListInfo,
        isTrue,
      );
      expect(htop, isA<AssistantRefusal>());
      expect(pdf, isA<PackageListInfo>());
    },
    skip: Platform.environment['FIR_AI_MODEL'] == null
        ? 'FIR_AI_MODEL is not set; the live model test is opt-in'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'Turkish cleanup and removal requests become Mole previews',
    () async {
      final mole = findMole();
      if (mole == null) {
        markTestSkipped('Mole is not installed on this computer');
        return;
      }
      final home = Directory.systemTemp.createTempSync('fir-assistant-mole-');
      addTearDown(() => home.deleteSync(recursive: true));
      final local = LocalProvider(homePathOverride: home.path);
      final context = AssistantContext(
        active: AssistantPanel(provider: local, path: home.path),
        local: local,
        mole: () => mole,
      );
      final service = LocalModelService(
        config: () => defaultLocalModelConfig(),
      );
      addTearDown(service.stop);
      final now = DateTime(2026, 12, 17, 15);

      // Only previews run (mo uninstall --dry-run); nothing is removed.
      Future<AssistantPlan?> ask(String request) async {
        final watch = Stopwatch()..start();
        final reply = await service.chat([
          AiMessage.system(AssistantTools.systemPromptFor(now)),
          AiMessage.user(request),
        ], tools: AssistantTools.forQuestion(request));
        final plan = reply.toolCalls.isEmpty
            ? null
            : await AssistantPlanner(
                context,
                now: () => now,
              ).plan(reply.toolCalls.first);
        final shown = switch (plan) {
          UninstallAppProposal(:final preview) =>
            '${preview.app.name} ${preview.files}',
          AssistantRefusal(:final reason, :final detail) => '$reason $detail',
          _ => '$plan',
        };
        // ignore: avoid_print
        print(
          'LIVE ${watch.elapsedMilliseconds} ms "$request" -> '
          '${[for (final c in reply.toolCalls) '${c.name} ${c.arguments}']} '
          '$shown ${reply.text}',
        );
        return plan;
      }

      final clean = await ask('Bilgisayarımdaki gereksiz önbellekleri temizle');
      final space = await ask('Macte yer açmak için temizlik yap');
      final vlc = await ask('VLC uygulamasını kaldır');
      final ghost = await ask('Photoshop programını bilgisayarımdan sil');

      expect(clean, isA<CleanScanTask>());
      expect(space, isA<CleanScanTask>());
      final removal = vlc! as UninstallAppProposal;
      expect(removal.preview.app.name, 'VLC');
      expect(removal.preview.files, isNotEmpty);
      expect(
        (ghost! as AssistantRefusal).reason,
        AssistantRefusalReason.appNotFound,
      );
    },
    skip: Platform.environment['FIR_AI_MODEL'] == null
        ? 'FIR_AI_MODEL is not set; the live model test is opt-in'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'Turkish zip requests keep what is left out and where it goes',
    () async {
      final home = Directory.systemTemp.createTempSync('fir-assistant-zip-');
      addTearDown(() => home.deleteSync(recursive: true));
      Directory('${home.path}/Projeler/eski').createSync(recursive: true);
      Directory('${home.path}/Documents').createSync();
      File('${home.path}/Projeler/a.txt').writeAsStringSync('a');
      File('${home.path}/paket.zip').writeAsStringSync('x');
      final local = LocalProvider(homePathOverride: home.path);
      final service = LocalModelService(
        config: () => defaultLocalModelConfig(),
      );
      addTearDown(service.stop);
      final container = ProviderContainer(
        overrides: [
          localModelServiceProvider.overrideWithValue(service),
          assistantContextProvider.overrideWithValue(
            () async => AssistantContext(
              active: AssistantPanel(provider: local, path: home.path),
              local: local,
            ),
          ),
          assistantRefreshPanelsProvider.overrideWithValue(() async {}),
        ],
      );
      addTearDown(container.dispose);
      final controller = container.read(assistantControllerProvider.notifier);
      Future<FileOperationProposal> ask(String request) async {
        controller.clear();
        await controller.send(request);
        return container
                .read(assistantControllerProvider)
                .items
                .whereType<AssistantProposalItem>()
                .single
                .proposal
            as FileOperationProposal;
      }

      final without =
          await ask(
                'Projeler klasöründeki dosyaları aynı dizine zip le ama eski '
                'klasörünü katma',
              )
              as CompressProposal;
      expect(without.excluded, ['eski']);
      expect(without.destPath, '${home.path}/Projeler');

      final named =
          await ask(
                'Projeler klasörünü Belgeler klasörüne yedek adıyla tar.gz olarak '
                'sıkıştır',
              )
              as CompressProposal;
      expect(named.destPath, '${home.path}/Documents');
      expect(named.fileName, 'yedek.tar.gz');

      final open =
          await ask('paket.zip arşivini Belgeler klasörüne aç')
              as ExtractProposal;
      expect(open.destPath, '${home.path}/Documents');
    },
    skip: Platform.environment['FIR_AI_MODEL'] == null
        ? 'FIR_AI_MODEL is not set; the live model test is opt-in'
        : false,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
