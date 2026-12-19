import 'dart:async';
import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_exception.dart';
import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/llama_server.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_error_report.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
import 'package:fir_file_manager/features/assistant/assistant_planner.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoVerification extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: false);
}

/// Answers with the replies a test queues and records what it was asked.
class _ScriptedModel extends LocalModelService {
  _ScriptedModel()
    : super(
        config: () async =>
            const LlamaServerConfig(serverPath: '', modelPath: ''),
      );

  final List<Object> replies = [];
  final List<List<AiMessage>> asked = [];
  final List<List<AiToolSpec>> toolsOffered = [];

  @override
  Future<AiReply> chat(
    List<AiMessage> messages, {
    List<AiToolSpec> tools = const [],
    bool thinking = false,
  }) async {
    asked.add(messages);
    toolsOffered.add(tools);
    final next = replies.removeAt(0);
    if (next is AiException) throw next;
    if (next is Completer<AiReply>) return next.future;
    return next as AiReply;
  }

  int cancels = 0;

  @override
  void cancel() => cancels++;
}

AiReply _call(String name, Map<String, Object?> arguments) => AiReply(
  text: '',
  toolCalls: [AiToolCall(id: 'c', name: name, arguments: arguments)],
);

void main() {
  late Directory home;
  late _ScriptedModel model;
  late ProviderContainer container;
  late int refreshes;

  AssistantController controller() =>
      container.read(assistantControllerProvider.notifier);
  AssistantState state() => container.read(assistantControllerProvider);

  setUp(() {
    home = Directory.systemTemp.createTempSync('fir-assistant-ui-');
    Directory('${home.path}/Desktop').createSync();
    Directory('${home.path}/Documents').createSync();
    File('${home.path}/Desktop/rapor.pdf').writeAsStringSync('pdf');
    final local = LocalProvider(homePathOverride: home.path);
    model = _ScriptedModel();
    refreshes = 0;
    container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(_NoVerification.new),
        localModelServiceProvider.overrideWithValue(model),
        assistantContextProvider.overrideWithValue(
          () async => AssistantContext(
            active: AssistantPanel(provider: local, path: home.path),
            local: local,
          ),
        ),
        assistantRefreshPanelsProvider.overrideWithValue(
          () async => refreshes++,
        ),
      ],
    );
  });

  tearDown(() {
    container.dispose();
    home.deleteSync(recursive: true);
  });

  final copyReport = _call('copy_items', {
    'sources': ['Masaüstü/rapor.pdf'],
    'destination': 'Belgeler',
  });

  test('a tool call waits for approval and changes nothing', () async {
    model.replies.add(copyReport);

    await controller().send('raporu belgelere kopyala');

    final items = state().items;
    expect(items.first, isA<AssistantUserItem>());
    final proposal = items.last as AssistantProposalItem;
    expect(proposal.status, ProposalStatus.pending);
    expect(proposal.proposal, isA<TransferProposal>());
    expect(File('${home.path}/Documents/rapor.pdf').existsSync(), isFalse);
  });

  test('an approved proposal runs and the panels refresh', () async {
    model.replies.add(copyReport);
    await controller().send('raporu belgelere kopyala');
    final id = state().items.last.id;

    await controller().approve(id);

    expect(
      (state().items.last as AssistantProposalItem).status,
      ProposalStatus.done,
    );
    expect(File('${home.path}/Documents/rapor.pdf').existsSync(), isTrue);
    expect(refreshes, 1);
  });

  test('a declined proposal never runs and cannot be approved later', () async {
    model.replies.add(copyReport);
    await controller().send('raporu belgelere kopyala');
    final id = state().items.last.id;

    controller().decline(id);
    await controller().approve(id);

    expect(
      (state().items.last as AssistantProposalItem).status,
      ProposalStatus.declined,
    );
    expect(File('${home.path}/Documents/rapor.pdf').existsSync(), isFalse);
  });

  test('an impossible call is shown with its reason', () async {
    model.replies.add(
      _call('copy_items', {
        'sources': ['yok.pdf'],
        'destination': 'Belgeler',
      }),
    );

    await controller().send('yok.pdf kopyala');

    final refusal = (state().items.last as AssistantRefusalItem).refusal;
    expect(refusal.reason, AssistantRefusalReason.notFound);
    expect(refusal.detail, 'yok.pdf');
  });

  test('a text answer is shown and later questions see it', () async {
    model.replies
      ..add(const AiReply(text: 'HTTP 423 kilit demektir.', toolCalls: []))
      ..add(const AiReply(text: 'Tekrar deneyin.', toolCalls: []));

    await controller().send('423 ne demek?');
    await controller().send('peki ne yapayım?');

    expect((state().items.last as AssistantReplyItem).text, 'Tekrar deneyin.');
    final second = model.asked.last;
    expect(second.map((m) => m.role), [
      AiRole.system,
      AiRole.user,
      AiRole.assistant,
      AiRole.user,
    ]);
    expect(second[2].content, 'HTTP 423 kilit demektir.');
  });

  test(
    'a model error becomes a message, and the panel is usable again',
    () async {
      model.replies.add(
        const AiException(AiErrorCode.modelMissing, 'no model file'),
      );

      await controller().send('merhaba');

      expect(
        (state().items.last as AssistantErrorItem).code,
        AiErrorCode.modelMissing,
      );
      expect(state().busy, isFalse);
    },
  );

  test('an empty answer is told instead of shown as nothing', () async {
    model.replies.add(const AiReply(text: ' ', toolCalls: []));

    await controller().send('merhaba');

    expect(
      (state().items.last as AssistantErrorItem).code,
      AiErrorCode.emptyAnswer,
    );
    expect(state().busy, isFalse);
  });

  test('a question can be stopped while the model thinks', () async {
    final late = Completer<AiReply>();
    model.replies.add(late);
    final asking = controller().send('Belgeleri zip le');
    await Future<void>.delayed(Duration.zero);
    expect(state().busy, isTrue);

    controller().stopAsking();

    expect(state().busy, isFalse);
    expect(model.cancels, 1);
    expect(
      (state().items.last as AssistantErrorItem).code,
      AiErrorCode.cancelled,
    );
    // An answer that still arrives is dropped, and a new question works.
    late.complete(copyReport);
    await asking;
    expect(state().items.whereType<AssistantProposalItem>(), isEmpty);
    model.replies.add(const AiReply(text: 'Tamam', toolCalls: []));
    await controller().send('merhaba');
    expect((state().items.last as AssistantReplyItem).text, 'Tamam');
  });

  test('a delete request is turned down without asking the model', () async {
    await controller().send('Masaüstündeki eski fotoğrafları sil');

    expect(model.asked, isEmpty);
    expect(
      (state().items.last as AssistantRefusalItem).refusal.reason,
      AssistantRefusalReason.cannotDelete,
    );
  });

  test('an empty question is ignored', () async {
    await controller().send('   ');

    expect(state().items, isEmpty);
    expect(model.asked, isEmpty);
  });

  group('explaining an error', () {
    test('opens the panel and asks without tools, secrets removed', () async {
      model.replies.add(
        const AiReply(
          text: '**Ne oldu:** Sunucu dosyayı kilitledi.\n* Biraz bekleyin.',
          toolCalls: [],
        ),
      );

      await controller().explain(
        const AssistantErrorReport(
          message: 'HTTP 423 Locked at https://melih:gizli123@nas.local/dav',
          operation: 'copy',
          source: 'Yerel',
          target: 'WebDAV nas',
        ),
      );

      expect(state().open, isTrue);
      expect(model.toolsOffered.single, isEmpty);
      final messages = model.asked.single;
      expect(messages.first.content, AssistantTools.explainPrompt);
      final prompt = messages.last.content;
      expect(prompt, contains('İşlem: copy'));
      expect(prompt, contains('Hedef: WebDAV nas'));
      expect(prompt, contains('https://***@nas.local/dav'));
      expect(prompt, isNot(contains('gizli123')));

      final shown = state().items.first as AssistantUserItem;
      expect(shown.kind, AssistantUserKind.explain);
      expect(shown.text, isNot(contains('gizli123')));
      expect(
        (state().items.last as AssistantReplyItem).text,
        'Ne oldu: Sunucu dosyayı kilitledi.\n• Biraz bekleyin.',
      );
    });

    test('a tool call in an explanation never becomes a proposal', () async {
      model.replies.add(copyReport);

      await controller().explain(
        const AssistantErrorReport(message: 'Permission denied'),
      );

      expect(state().items.whereType<AssistantProposalItem>(), isEmpty);
    });
  });

  group('redactSecrets', () {
    for (final (input, secret) in [
      ('ftp://user:pa55@host/x failed', 'pa55'),
      ('Authorization: Basic dXNlcjpwYXNz', 'dXNlcjpwYXNz'),
      ('header Bearer abc.def.ghi rejected', 'abc.def.ghi'),
      ('password=hunter2 wrong', 'hunter2'),
      ('parola: "çok gizli" hatalı', 'çok gizli'),
      ('api_key=sk-123 invalid', 'sk-123'),
    ]) {
      test(input, () {
        final redacted = redactSecrets(input);
        expect(redacted, isNot(contains(secret)));
        expect(redacted, contains('***'));
      });
    }

    test('ordinary errors stay as they are', () {
      const text = 'SocketException: Connection refused (192.168.1.5:445)';
      expect(redactSecrets(text), text);
    });
  });

  group('errorHints', () {
    for (final (message, expected) in [
      ('HTTP 423 Locked', 'HTTP 423'),
      ('SocketException: Connection timed out, errno = 60', 'Zaman aşımı'),
      ('Connection refused (OS Error, errno = 61)', 'Bağlantı reddedildi'),
      ('Permission denied: /Volumes/x', 'İzin hatası'),
      ('No space left on device (errno = 28)', 'Disk dolu'),
      ('Failed host lookup: nas.local', 'Sunucu adı çözülemedi'),
      ('Connection Reset by peer', 'yarıda kesildi'),
    ]) {
      test(message, () {
        expect(errorHints(message).join(' '), contains(expected));
      });
    }

    test('an unknown message gets no hints', () {
      expect(errorHints('Something odd happened'), isEmpty);
    });

    test('the hints reach the model', () {
      const report = AssistantErrorReport(message: 'HTTP 423 Locked');
      expect(report.toPrompt(), contains('Bilinen bilgi: HTTP 423'));
    });
  });
}
