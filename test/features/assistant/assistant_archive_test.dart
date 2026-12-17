import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_executor.dart';
import 'package:fir_file_manager/features/assistant/assistant_planner.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
import 'package:fir_file_manager/features/file_operations/archive_models.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

class _NoVerification extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: false);
}

void main() {
  late Directory home;
  late LocalProvider local;

  String at(String relative) => '${home.path}/$relative';

  setUp(() {
    home = Directory.systemTemp.createTempSync('fir-assistant-zip-');
    local = LocalProvider(homePathOverride: home.path);
    Directory(at('Documents')).createSync();
    Directory(at('Projeler/eski')).createSync(recursive: true);
    Directory(at('Projeler/yeni')).createSync();
    File(at('Projeler/a.txt')).writeAsStringSync('a');
    File(at('Projeler/b.log')).writeAsStringSync('b');
    File(at('Projeler/eski/c.txt')).writeAsStringSync('c');
    File(at('Projeler/yeni/d.txt')).writeAsStringSync('d');
  });

  tearDown(() => home.deleteSync(recursive: true));

  Future<AssistantPlan> plan(
    String tool,
    Map<String, Object?> arguments, {
    AssistantPanel? active,
  }) => AssistantPlanner(
    AssistantContext(
      active: active ?? AssistantPanel(provider: local, path: home.path),
      local: local,
    ),
  ).plan(AiToolCall(id: 'c', name: tool, arguments: arguments));

  Set<String> names(CompressProposal proposal) => {
    for (final entry in proposal.sources) entry.name,
  };

  group('compress', () {
    test('a folder is archived beside itself under its own name', () async {
      final result = await plan(AssistantTools.compress, {
        'sources': ['Projeler'],
      });

      final proposal = result as CompressProposal;
      expect(names(proposal), {'Projeler'});
      expect(proposal.destPath, home.path);
      expect(proposal.archiveName, 'Projeler');
      expect(proposal.format, ArchiveFormat.zip);
      expect(proposal.excluded, isEmpty);
    });

    test('the files of a folder, without one subfolder, stay in it', () async {
      final result = await plan(AssistantTools.compress, {
        'sources': ['Projeler'],
        'contents_only': true,
        'exclude': ['Eski'],
      });

      final proposal = result as CompressProposal;
      expect(names(proposal), {'a.txt', 'b.log', 'yeni'});
      expect(proposal.excluded, ['Eski']);
      expect(proposal.destPath, at('Projeler'));
      expect(proposal.archiveName, 'Projeler');
    });

    test('an exclusion keeps the folder and applies at any depth', () async {
      final result = await plan(AssistantTools.compress, {
        'sources': ['Projeler'],
        'exclude': ['*.log', '/eski/'],
      });

      final proposal = result as CompressProposal;
      expect(names(proposal), {'Projeler'});
      expect(proposal.destPath, home.path);
      expect(proposal.excluded, ['*.log', 'eski']);
      expect(proposal.exclusion!.excludesPath('yeni/eski/x.txt'), isTrue);
      expect(proposal.exclusion!.excludesPath('yeni/d.txt'), isFalse);
    });

    test('"eski klasörü" as the model writes it means the folder', () async {
      final result = await plan(AssistantTools.compress, {
        'sources': ['Projeler'],
        'exclude': ['eski klasörünü'],
      });

      expect((result as CompressProposal).excluded, ['eski']);
    });

    test('name, format and destination can be given', () async {
      final result = await plan(AssistantTools.compress, {
        'sources': ['Projeler/a.txt', 'Projeler/yeni'],
        'destination': 'Belgeler',
        'name': 'yedek.tar.gz',
        'format': 'tar.gz',
      });

      final proposal = result as CompressProposal;
      expect(names(proposal), {'a.txt', 'yeni'});
      expect(proposal.destPath, at('Documents'));
      expect(proposal.archiveName, 'yedek');
      expect(proposal.format, ArchiveFormat.tarGz);
    });

    test('an archive that already exists is not overwritten', () async {
      File(at('Projeler.zip')).writeAsStringSync('eski');

      final result = await plan(AssistantTools.compress, {
        'sources': ['Projeler'],
      });

      expect(
        (result as AssistantRefusal).reason,
        AssistantRefusalReason.alreadyExists,
      );
      expect(result.detail, 'Projeler.zip');
    });

    test('excluding everything leaves nothing to archive', () async {
      final result = await plan(AssistantTools.compress, {
        'sources': ['Projeler/yeni'],
        'contents_only': true,
        'exclude': ['*'],
      });

      expect(
        (result as AssistantRefusal).reason,
        AssistantRefusalReason.nothingToArchive,
      );
    });

    test('a remote panel cannot be archived', () async {
      final remote = MockStorageProvider();
      await remote.mkdir('/uzak');

      final result = await plan(AssistantTools.compress, {
        'sources': ['uzak'],
      }, active: AssistantPanel(provider: remote, path: '/'));

      expect(
        (result as AssistantRefusal).reason,
        AssistantRefusalReason.archiveNotLocal,
      );
    });
  });

  test(
    '"panel 1" and "panel 2" are the panels as numbered on screen',
    () async {
      Directory(at('proje/firfilemanager5/build')).createSync(recursive: true);
      File(at('proje/firfilemanager5/a.txt')).writeAsStringSync('a');
      final first = AssistantPanel(provider: local, path: at('proje'));
      final second = AssistantPanel(provider: local, path: at('Documents'));

      final result =
          await AssistantPlanner(
            AssistantContext(
              active: second,
              other: first,
              numbered: [first, second],
              local: local,
            ),
          ).plan(
            const AiToolCall(
              id: 'c',
              name: AssistantTools.compress,
              arguments: {
                'sources': ['panel 1/firfilemanager5'],
                'exclude': ['/build'],
                'destination': "Panel 2'ye",
                'name': 'firfilemanager5',
              },
            ),
          );

      final proposal = result as CompressProposal;
      expect(names(proposal), {'firfilemanager5'});
      expect(proposal.excluded, ['build']);
      expect(proposal.destPath, at('Documents'));
      expect(proposal.fileName, 'firfilemanager5.zip');
    },
  );

  test('"." is the folder the active panel shows', () async {
    final result = await plan(
      AssistantTools.compress,
      {
        'sources': ['.'],
        'contents_only': true,
      },
      active: AssistantPanel(provider: local, path: at('Projeler')),
    );

    final proposal = result as CompressProposal;
    expect(names(proposal), {'a.txt', 'b.log', 'eski', 'yeni'});
    expect(proposal.destPath, at('Projeler'));
  });

  test('a name that is not found comes with the close ones', () async {
    final typo = await plan(AssistantTools.compress, {
      'sources': ['Projeler/yen'],
    });
    final elsewhere = await plan(AssistantTools.compress, {
      'sources': ['projelr'],
    });

    expect((typo as AssistantRefusal).reason, AssistantRefusalReason.notFound);
    expect(typo.suggestions, ['~/Projeler/yeni']);
    expect((elsewhere as AssistantRefusal).suggestions, ['~/Projeler']);
  });

  group('extract', () {
    setUp(() {
      final archive = Archive()..addFile(ArchiveFile.string('x.txt', 'x'));
      File(
        at('Documents/paket.zip'),
      ).writeAsBytesSync(ZipEncoder().encode(archive));
    });

    test('an archive opens beside itself', () async {
      final result = await plan(AssistantTools.extract, {
        'archive': 'Belgeler/paket.zip',
      });

      final proposal = result as ExtractProposal;
      expect(proposal.archive.path, at('Documents/paket.zip'));
      expect(proposal.destPath, at('Documents'));
    });

    test('a file that is not an archive is refused', () async {
      final result = await plan(AssistantTools.extract, {
        'archive': 'Projeler/a.txt',
      });

      expect(
        (result as AssistantRefusal).reason,
        AssistantRefusalReason.notAnArchive,
      );
    });
  });

  group('approved archives run through the operation engine', () {
    late ProviderContainer container;
    late AssistantExecutor executor;

    setUp(() {
      container = ProviderContainer(
        overrides: [settingsProvider.overrideWith(_NoVerification.new)],
      );
      executor = AssistantExecutor(
        container.read(fileOperationsServiceProvider.notifier),
      );
    });

    tearDown(() => container.dispose());

    test('zip without a subfolder, then open it elsewhere', () async {
      Directory(at('Projeler/yeni/eski')).createSync();
      File(at('Projeler/yeni/eski/e.txt')).writeAsStringSync('e');
      final zip = await plan(AssistantTools.compress, {
        'sources': ['Projeler'],
        'exclude': ['eski'],
      });

      final zipped = await executor.run(zip as FileOperationProposal);
      expect(zipped!.state, TransferState.completed);
      final archive = ZipDecoder().decodeBytes(
        File(at('Projeler.zip')).readAsBytesSync(),
      );
      final stored = {
        for (final file in archive.files)
          if (file.isFile) file.name,
      };
      expect(stored, {
        'Projeler/a.txt',
        'Projeler/b.log',
        'Projeler/yeni/d.txt',
      });

      final unzip = await plan(AssistantTools.extract, {
        'archive': 'Projeler.zip',
        'destination': 'Belgeler',
      });
      final unzipped = await executor.run(unzip as FileOperationProposal);

      expect(unzipped!.state, TransferState.completed);
      final opened = at('Documents/Projeler/Projeler');
      expect(File('$opened/yeni/d.txt').readAsStringSync(), 'd');
      expect(Directory('$opened/eski').existsSync(), isFalse);
      expect(Directory('$opened/yeni/eski').existsSync(), isFalse);
    });
  });
}
