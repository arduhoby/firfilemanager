import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/ai/llama_server.dart';
import 'package:fir_file_manager/core/ai/local_model_service.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_controller.dart';
import 'package:fir_file_manager/features/assistant/assistant_file_search.dart';
import 'package:fir_file_manager/features/assistant/assistant_planner.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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

void main() {
  late Directory home;
  late LocalProvider local;
  final now = DateTime(2026, 12, 17, 15);

  String at(String relative) => '${home.path}/$relative';

  void file(String relative, int size, {DateTime? modified}) {
    final target = File(at(relative))..createSync(recursive: true);
    target.writeAsBytesSync(List.filled(size, 0));
    if (modified != null) target.setLastModifiedSync(modified);
  }

  setUp(() {
    home = Directory.systemTemp.createTempSync('fir-assistant-search-');
    local = LocalProvider(homePathOverride: home.path);
    file('Documents/rapor-2026.pdf', 3000, modified: DateTime(2026, 12, 10));
    file('Documents/eski/Rapor-2019.PDF', 1000, modified: DateTime(2019));
    file('Documents/notlar.txt', 10, modified: DateTime(2026, 12, 16));
    file('Pictures/tatil/IMG_1.jpg', 5000, modified: DateTime(2026, 7));
    file('Pictures/tatil/IMG_2.HEIC', 9000, modified: DateTime(2026, 7));
    file('Movies/film.mov', 20000, modified: DateTime(2025));
    file('.gizli/sakli.pdf', 50000);
    file('Documents/.DS_Store', 100);
  });

  tearDown(() => home.deleteSync(recursive: true));

  group('query from the model', () {
    test('sizes, days and kinds', () {
      final query = parseFileQuery({
        'name': ' rapor ',
        'kind': 'document',
        'min_size_mb': '1,5',
        'modified_within_days': 7,
        'older_than_days': 1,
      }, now);
      expect(query.name, 'rapor');
      expect(query.kind, FileKind.document);
      expect(query.minBytes, 1572864);
      expect(query.modifiedAfter, DateTime(2026, 12, 10, 15));
      expect(query.modifiedBefore, DateTime(2026, 12, 16, 15));
    });

    test('a bare star is no condition', () {
      expect(parseFileQuery({'name': '*.*'}, now).isEmpty, isTrue);
      expect(parseFileQuery({'kind': 'other'}, now).isEmpty, isTrue);
      expect(parseFileQuery({'min_size_mb': -3}, now).isEmpty, isTrue);
    });

    test('a pattern or a part of the name, ignoring case', () {
      final pdf = const FileQuery(name: '*.pdf').matcher();
      final part = const FileQuery(name: 'RAPOR').matcher();
      expect(pdf('Rapor-2019.PDF', 1, null), isTrue);
      expect(pdf('rapor.pdf.zip', 1, null), isFalse);
      expect(part('rapor-2026.pdf', 1, null), isTrue);
      expect(part('notlar.txt', 1, null), isFalse);
    });
  });

  group('search', () {
    Future<FileSearchResult> search(FileQuery query) =>
        const FileSearch().search(local, home.path, query);

    test('PDFs newest first, hidden ones left out', () async {
      final result = await search(const FileQuery(name: '*.pdf'));
      expect(
        [for (final file in result.files) file.name],
        ['rapor-2026.pdf', 'Rapor-2019.PDF'],
      );
      expect(result.files.first.folder, at('Documents'));
      expect(result.scanned, 6);
    });

    test('photos, big files and recent changes', () async {
      final photos = await search(const FileQuery(kind: FileKind.image));
      final big = await search(const FileQuery(minBytes: 8000));
      final recent = await search(
        FileQuery(modifiedAfter: DateTime(2026, 12, 15)),
      );
      expect(photos.total, 2);
      expect(
        [for (final file in big.files) file.name],
        ['IMG_2.HEIC', 'film.mov'],
      );
      expect(recent.files.single.name, 'notlar.txt');
    });

    test('a stopped search keeps what it found', () async {
      final cancel = CancelToken()..cancel();
      final result = await const FileSearch().search(
        local,
        home.path,
        const FileQuery(name: 'rapor'),
        cancel: cancel,
      );
      expect(result.gaps.cancelled, isTrue);
    });
  });

  test('analysis: biggest items, largest files, kinds and hidden', () async {
    final analysis = await const FileSearch().analyze(local, home.path);

    expect(analysis.files, 8);
    expect(analysis.bytes, 88110);
    expect(analysis.hiddenBytes, 50100);
    expect(
      [for (final child in analysis.children) (child.name, child.bytes)],
      [
        ('.gizli', 50000),
        ('Movies', 20000),
        ('Pictures', 14000),
        ('Documents', 4110),
      ],
    );
    expect(analysis.children.first.isFolder, isTrue);
    expect(analysis.largest.first.name, 'film.mov');
    expect(analysis.largest.any((file) => file.name == 'sakli.pdf'), isFalse);
    expect(analysis.byKind[FileKind.image], 14000);
    expect(analysis.byKind[FileKind.document], 4010);
    expect(analysis.space, isA<DiskSpaceInfo>());
  });

  group('planner and controller', () {
    late ProviderContainer container;
    late _ScriptedModel model;
    final revealed = <String>[];

    AssistantController controller() =>
        container.read(assistantControllerProvider.notifier);
    List<AssistantItem> items() =>
        container.read(assistantControllerProvider).items;

    Future<AssistantTaskItem> finished() async {
      for (var i = 0; i < 200; i++) {
        final task = items().whereType<AssistantTaskItem>().last;
        if (task.status != TaskStatus.running) return task;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      fail('the task did not finish');
    }

    setUp(() {
      model = _ScriptedModel();
      revealed.clear();
      container = ProviderContainer(
        overrides: [
          localModelServiceProvider.overrideWithValue(model),
          assistantContextProvider.overrideWithValue(
            () async => AssistantContext(
              active: AssistantPanel(provider: local, path: home.path),
              local: local,
            ),
          ),
          assistantRefreshPanelsProvider.overrideWithValue(() async {}),
          assistantRevealProvider.overrideWithValue(
            (provider, folder) async => revealed.add(folder),
          ),
        ],
      );
    });

    tearDown(() => container.dispose());

    AiReply call(String name, Map<String, Object?> arguments) => AiReply(
      text: '',
      toolCalls: [AiToolCall(id: 'c', name: name, arguments: arguments)],
    );

    test('a search runs at once in the named folder', () async {
      model.replies.add(
        call(AssistantTools.findFiles, {'folder': 'Belgeler', 'name': 'rapor'}),
      );

      await controller().send('belgelerde rapor ara');
      final task = await finished();

      expect(task.task.root, at('Documents'));
      expect(task.search!.total, 2);
      await container.read(assistantRevealProvider)(
        local,
        task.search!.files.first.folder,
      );
      expect(revealed, [at('Documents')]);
    });

    test('an empty search and a missing folder are refused', () async {
      model.replies
        ..add(call(AssistantTools.findFiles, {'name': '*'}))
        ..add(call(AssistantTools.analyzeDisk, {'folder': 'Yok'}));

      await controller().send('bir şey bul');
      await controller().send('yok klasörünü incele');

      final refusals = items().whereType<AssistantRefusalItem>().toList();
      expect(refusals.first.refusal.reason, AssistantRefusalReason.emptySearch);
      expect(refusals.last.refusal.reason, AssistantRefusalReason.notFound);
      expect(items().whereType<AssistantTaskItem>(), isEmpty);
    });

    test('an analysis of the open folder can be stopped', () async {
      model.replies.add(call(AssistantTools.analyzeDisk, {}));

      await controller().send('disk neyle dolu');
      final running = items().whereType<AssistantTaskItem>().single;
      expect(running.task.root, home.path);
      controller().stopTask(running.id);
      final task = await finished();

      expect(task.status, anyOf(TaskStatus.cancelled, TaskStatus.done));
      expect(task.analysis, isNotNull);
    });
  });
}
