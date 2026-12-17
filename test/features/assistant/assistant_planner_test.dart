import 'dart:io';

import 'package:fir_file_manager/core/ai/ai_models.dart';
import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/assistant/assistant_context.dart';
import 'package:fir_file_manager/features/assistant/assistant_executor.dart';
import 'package:fir_file_manager/features/assistant/assistant_planner.dart';
import 'package:fir_file_manager/features/assistant/assistant_tools.dart';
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
  late String projects;

  String at(String relative) => '${home.path}/$relative';

  setUp(() {
    home = Directory.systemTemp.createTempSync('fir-assistant-');
    local = LocalProvider(homePathOverride: home.path);
    for (final folder in ['Desktop', 'Documents', 'Downloads', 'Projeler']) {
      Directory(at(folder)).createSync();
    }
    projects = at('Projeler');
    File(at('Desktop/rapor.pdf')).writeAsStringSync('pdf');
    File(at('Projeler/notlar.txt')).writeAsStringSync('not');
    Directory(at('Projeler/eski')).createSync();
  });

  tearDown(() => home.deleteSync(recursive: true));

  AssistantPlanner planner({AssistantPanel? other}) => AssistantPlanner(
    AssistantContext(
      active: AssistantPanel(provider: local, path: projects),
      other: other,
      local: local,
    ),
  );

  Future<AssistantPlan> plan(
    String tool,
    Map<String, Object?> arguments, {
    AssistantPanel? other,
  }) => planner(
    other: other,
  ).plan(AiToolCall(id: 'c', name: tool, arguments: arguments));

  group('paths', () {
    test('Turkish home folder names reach the real folders', () async {
      final result = await plan(AssistantTools.copy, {
        'sources': ['Masaüstü/rapor.pdf'],
        'destination': '"Belgeler"',
      });

      final proposal = result as TransferProposal;
      expect(proposal.isMove, isFalse);
      expect(proposal.sources.single.path, at('Desktop/rapor.pdf'));
      expect(proposal.destPath, at('Documents'));
    });

    test('İndirilenler with a capital İ is the Downloads folder', () async {
      final result = await plan(AssistantTools.move, {
        'sources': ['notlar.txt'],
        'destination': 'İndirilenler',
      });

      expect((result as TransferProposal).destPath, at('Downloads'));
    });

    test('a name is looked up in the active panel first', () async {
      final result = await plan(AssistantTools.move, {
        'sources': ['notlar.txt'],
        'destination': '~/Documents',
      });

      final proposal = result as TransferProposal;
      expect(proposal.isMove, isTrue);
      expect(proposal.sources.single.path, at('Projeler/notlar.txt'));
      expect(proposal.destPath, at('Documents'));
    });

    test(
      '"eski klasör" written for the folder "eski" still finds it',
      () async {
        final result = await plan(AssistantTools.move, {
          'sources': ['~/Projeler/eski klasör'],
          'destination': home.path,
        });

        expect(
          (result as TransferProposal).sources.single.path,
          at('Projeler/eski'),
        );
      },
    );

    test('the other panel is searched too', () async {
      final remote = MockStorageProvider(displayName: 'NAS')
        ..addEntry(FileEntry(name: 'yedek', path: '/yedek', isDirectory: true));

      final result = await plan(AssistantTools.copy, {
        'sources': ['notlar.txt'],
        'destination': 'yedek',
      }, other: AssistantPanel(provider: remote, path: '/'));

      final proposal = result as TransferProposal;
      expect(proposal.destProvider, same(remote));
      expect(proposal.destPath, '/yedek');
    });
  });

  group('refusals', () {
    Future<void> expectRefusal(
      String tool,
      Map<String, Object?> arguments,
      AssistantRefusalReason reason,
    ) async {
      final result = await plan(tool, arguments);
      expect(result, isA<AssistantRefusal>());
      expect((result as AssistantRefusal).reason, reason);
    }

    test(
      'a missing source',
      () => expectRefusal(AssistantTools.copy, {
        'sources': ['yok.txt'],
        'destination': 'Belgeler',
      }, AssistantRefusalReason.notFound),
    );

    test(
      'a file as destination',
      () => expectRefusal(AssistantTools.copy, {
        'sources': ['notlar.txt'],
        'destination': 'Masaüstü/rapor.pdf',
      }, AssistantRefusalReason.notAFolder),
    );

    test(
      'a remote address',
      () => expectRefusal(AssistantTools.copy, {
        'sources': ['notlar.txt'],
        'destination': 'sftp://sunucu/yedek',
      }, AssistantRefusalReason.remoteNotSupported),
    );

    test(
      'no destination',
      () => expectRefusal(AssistantTools.copy, {
        'sources': ['notlar.txt'],
      }, AssistantRefusalReason.missingArgument),
    );

    test(
      'a tool the app does not have',
      () => expectRefusal(
        'format_disk',
        const {},
        AssistantRefusalReason.unknownTool,
      ),
    );

    test(
      'a new name with a path in it',
      () => expectRefusal(AssistantTools.rename, {
        'path': 'notlar.txt',
        'new_name': '../dışarı.txt',
      }, AssistantRefusalReason.invalidName),
    );

    test(
      'a new name that is taken',
      () => expectRefusal(AssistantTools.rename, {
        'path': 'notlar.txt',
        'new_name': 'eski',
      }, AssistantRefusalReason.alreadyExists),
    );

    test(
      'a folder that exists',
      () => expectRefusal(AssistantTools.createFolder, {
        'path': 'eski',
      }, AssistantRefusalReason.alreadyExists),
    );

    test(
      'a path that climbs with ..',
      () => expectRefusal(AssistantTools.copy, {
        'sources': ['Belgeler/../notlar.txt'],
        'destination': 'Belgeler',
      }, AssistantRefusalReason.notFound),
    );

    test(
      'a folder inside a missing folder',
      () => expectRefusal(AssistantTools.createFolder, {
        'path': 'yok/yeni',
      }, AssistantRefusalReason.notFound),
    );
  });

  test('a rename and a new folder are proposed with checked names', () async {
    final rename = await plan(AssistantTools.rename, {
      'path': 'notlar.txt',
      'new_name': 'toplanti-notlari.txt',
    });
    final folder = await plan(AssistantTools.createFolder, {
      'path': 'Belgeler/2027',
    });

    expect((rename as RenameProposal).newName, 'toplanti-notlari.txt');
    final created = folder as CreateFolderProposal;
    expect(created.parentPath, at('Documents'));
    expect(created.name, '2027');
  });

  test('planning changes nothing on disk', () async {
    await plan(AssistantTools.move, {
      'sources': ['notlar.txt'],
      'destination': 'Belgeler',
    });

    expect(File(at('Projeler/notlar.txt')).existsSync(), isTrue);
    expect(Directory(at('Documents')).listSync(), isEmpty);
  });

  group('approved proposals run through the operation engine', () {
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

    test('copy', () async {
      final proposal = await plan(AssistantTools.copy, {
        'sources': ['Masaüstü/rapor.pdf'],
        'destination': 'Belgeler',
      });

      final result = await executor.run(proposal as FileOperationProposal);

      expect(result!.state, TransferState.completed);
      expect(File(at('Documents/rapor.pdf')).readAsStringSync(), 'pdf');
      expect(File(at('Desktop/rapor.pdf')).existsSync(), isTrue);
    });

    test('copy onto an existing name keeps both', () async {
      File(at('Documents/rapor.pdf')).writeAsStringSync('eski');
      final proposal = await plan(AssistantTools.copy, {
        'sources': ['Masaüstü/rapor.pdf'],
        'destination': 'Belgeler',
      });

      await executor.run(proposal as FileOperationProposal);

      expect(File(at('Documents/rapor.pdf')).readAsStringSync(), 'eski');
      expect(Directory(at('Documents')).listSync(), hasLength(2));
    });

    test('move', () async {
      final proposal = await plan(AssistantTools.move, {
        'sources': ['notlar.txt'],
        'destination': 'Belgeler',
      });

      await executor.run(proposal as FileOperationProposal);

      expect(File(at('Documents/notlar.txt')).existsSync(), isTrue);
      expect(File(at('Projeler/notlar.txt')).existsSync(), isFalse);
    });

    test('rename and new folder', () async {
      final rename = await plan(AssistantTools.rename, {
        'path': 'notlar.txt',
        'new_name': 'toplanti.txt',
      });
      final folder = await plan(AssistantTools.createFolder, {
        'path': 'Belgeler/2027',
      });

      await executor.run(rename as FileOperationProposal);
      await executor.run(folder as FileOperationProposal);

      expect(File(at('Projeler/toplanti.txt')).existsSync(), isTrue);
      expect(Directory(at('Documents/2027')).existsSync(), isTrue);
    });
  });
}
