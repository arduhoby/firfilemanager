import 'dart:io';

import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:fir_file_manager/features/settings/old_model_row.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _Settings extends Settings {
  _Settings(this._state);
  final SettingsState _state;

  @override
  SettingsState build() => _state;
}

/// Deletes at once, or fails as a test asks, and notes what it was given.
class _Engine extends FileOperationsService {
  final deleted = <String>[];
  var fails = false;

  @override
  Future<void> delete({
    required StorageProvider provider,
    required List<FileEntry> entries,
    bool hideProgress = false,
    bool wipe = false,
    CancelToken? operationCancelToken,
  }) async {
    if (fails) throw Exception('locked');
    for (final entry in entries) {
      deleted.add(entry.path);
      File(entry.path).deleteSync();
    }
  }
}

void main() {
  late Directory home;
  late _Engine engine;

  setUp(() {
    home = Directory.systemTemp.createTempSync('fir-old-model-');
    engine = _Engine();
  });
  tearDown(() => home.deleteSync(recursive: true));

  String file(String folder, String name) {
    final target = File(p.join(home.path, folder, name))
      ..createSync(recursive: true)
      ..writeAsStringSync('model');
    return target.path;
  }

  ProviderContainer containerWith(SettingsState settings) {
    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(() => _Settings(settings)),
        oldModelFolderProvider.overrideWithValue(
          () async => p.join(home.path, 'app'),
        ),
        fileOperationsServiceProvider.overrideWith(() => engine),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<Set<String>> found(SettingsState settings) async {
    final container = containerWith(settings)
      ..listen(oldModelFilesProvider, (_, _) {});
    final files = await container.read(oldModelFilesProvider.future);
    return {for (final file in files) file.path};
  }

  test('only what the app downloaded is offered', () async {
    final model = file('app', oldModelFileName);
    final part = file('arsiv', '$oldModelFileName.part');
    file('app', 'baska.gguf');
    file('arsiv', 'notlar.txt');

    expect(await found(const SettingsState(loaded: true)), {model});
    expect(
      await found(
        SettingsState(loaded: true, aiModelFolder: p.join(home.path, 'arsiv')),
      ),
      {model, part},
    );
  });

  test('a model file the user chose is left alone', () async {
    final chosen = file('app', oldModelFileName);
    expect(
      await found(SettingsState(loaded: true, aiModelPath: chosen)),
      isEmpty,
    );
  });

  test(
    'a link to a model elsewhere is left alone',
    () async {
      final elsewhere = file('arsiv', 'model.gguf');
      Directory(p.join(home.path, 'app')).createSync();
      Link(p.join(home.path, 'app', oldModelFileName)).createSync(elsewhere);
      expect(await found(const SettingsState(loaded: true)), isEmpty);
    },
    skip: Platform.isWindows ? 'Links need admin rights on Windows' : false,
  );

  test('the engine deletes the model and nothing next to it', () async {
    final model = file('app', oldModelFileName);
    final other = file('app', 'baska.gguf');
    final container = ProviderContainer(
      overrides: [
        settingsProvider.overrideWith(
          () => _Settings(const SettingsState(loaded: true)),
        ),
        oldModelFolderProvider.overrideWithValue(() async => p.dirname(model)),
      ],
    );
    addTearDown(container.dispose);
    container.listen(oldModelFilesProvider, (_, _) {});

    await container
        .read(fileOperationsServiceProvider.notifier)
        .delete(
          provider: LocalProvider(),
          entries: await container.read(oldModelFilesProvider.future),
        );

    expect(File(model).existsSync(), isFalse);
    expect(File(other).existsSync(), isTrue);
  });

  Future<void> show(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: containerWith(const SettingsState(loaded: true)),
        child: const MaterialApp(
          locale: Locale('tr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: OldModelRow()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final row = find.byKey(const ValueKey('assistant-old-model'));
  final confirm = find.byKey(const ValueKey('assistant-old-model-confirm'));

  testWidgets('without an old model there is nothing to see', (tester) async {
    await show(tester);
    expect(row, findsNothing);
  });

  testWidgets('it is deleted only after the question', (tester) async {
    final model = file('app', oldModelFileName);
    await show(tester);

    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();
    expect(find.textContaining(model), findsOneWidget);
    await tester.tap(find.text('İptal'));
    await tester.pumpAndSettle();
    expect(File(model).existsSync(), isTrue);
    expect(engine.deleted, isEmpty);

    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(engine.deleted, [model]);
    expect(row, findsNothing);
  });

  testWidgets('a file that cannot be deleted is told', (tester) async {
    file('app', oldModelFileName);
    engine.fails = true;
    await show(tester);
    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.textContaining('silinemedi'), findsOneWidget);
    expect(row, findsOneWidget);
  });
}
