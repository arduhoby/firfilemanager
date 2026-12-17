// The whole assistant path with the real model: a Turkish request, the
// model's tool call, the planner's checks and the operation engine.
// Opt-in: set FIR_AI_MODEL to a GGUF file.
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_error_report.dart';
import 'package:fir_file_manager/features/assistant/assistant_executor.dart';
import 'package:fir_file_manager/features/assistant/assistant_planner.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
        ], tools: AssistantTools.all);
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
        await executor.run(plan as AssistantProposal);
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
}
