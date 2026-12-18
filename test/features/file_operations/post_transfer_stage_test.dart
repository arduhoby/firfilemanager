// Faz 6c: after the last byte was sent, a transfer can still wait on the
// server (WebDAV publish/check) and on the engine's verification. That wait
// used to look like a frozen 100 %: the WebDAV stage label was overwritten
// with the file name on its way through the Local provider and the engine,
// and the engine published nothing while it verified. Stages now travel in
// TransferProgress.stage and reach the progress display.
import 'dart:io';

import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_state.dart';
import 'package:fir_file_manager/features/file_operations/operation_manager/operation_job.dart';
import 'package:fir_file_manager/features/shell_adaptive/widgets/progress_stage_text.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:webdav_client/webdav_client.dart' as dav;

import '../../support/fake_webdav_server.dart';

class _VerifyingSettings extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: true);
}

/// The copy path opens the app database for a remote target; keep it in a
/// temporary folder.
class _TempPathProvider extends PathProviderPlatform {
  final Directory root = Directory.systemTemp.createTempSync('fir-stage-data-');

  @override
  Future<String?> getApplicationSupportPath() async => root.path;

  @override
  Future<String?> getApplicationDocumentsPath() async => root.path;

  @override
  Future<String?> getTemporaryPath() async => root.path;
}

void main() {
  PathProviderPlatform.instance = _TempPathProvider();

  group('progress model and display', () {
    test('copyWith keeps the stage', () {
      final staged = TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.inProgress,
        stage: 'Sunucuda yayınlanıyor',
      );
      expect(
        staged.copyWith(operation: TransferOperation.copy).stage,
        'Sunucuda yayınlanıyor',
      );
    });

    test('the file line names the stage, then the file', () {
      final staged = TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.inProgress,
        stage: 'Hedef doğrulanıyor',
      );
      expect(
        progressFileLine(staged, fileName: 'a.bin', filePrefix: 'Dosya: '),
        'Hedef doğrulanıyor… • a.bin',
      );
      expect(progressFileLine(staged, fileName: ''), 'Hedef doğrulanıyor…');
    });

    test('without a stage the file line is unchanged', () {
      final plain = TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.inProgress,
      );
      expect(
        progressFileLine(plain, fileName: 'a.bin', filePrefix: 'Dosya: '),
        'Dosya: a.bin',
      );
      expect(progressFileLine(plain, fileName: ''), 'İşleniyor...');
    });
  });

  test('local → WebDAV copy shows the server and verification stages with '
      'the file name', () async {
    final server = FakeWebdavServer();
    final client = dav.newClient(await server.start());
    final webdav = WebdavProvider.withClient(
      profile: ConnectionProfile(type: ConnectionType.webdav, name: 'wire'),
      password: null,
      client: client,
      splittingEnabled: false,
    );
    final work = await Directory.systemTemp.createTemp('fir_stage_');
    final container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(_VerifyingSettings.new)],
    );
    addTearDown(() async {
      container.dispose();
      client.c.close(force: true);
      await server.stop();
      await work.delete(recursive: true);
    });
    final file = File(p.join(work.path, 'a.bin'))
      ..writeAsBytesSync(List<int>.filled(4096, 3));
    final published = <TransferProgress>[];
    container.listen<TransferProgress?>(operationProgressProvider, (_, next) {
      if (next != null) published.add(next);
    });
    final jobs = <OperationJobSnapshot>[];
    final jobSubscription = container
        .read(fileOperationsServiceProvider.notifier)
        .operationSnapshots
        .listen(jobs.addAll);
    addTearDown(jobSubscription.cancel);

    final result = await container
        .read(fileOperationsServiceProvider.notifier)
        .copy(
          sourceProvider: LocalProvider(),
          entries: [
            FileEntry(
              name: 'a.bin',
              path: file.path,
              isDirectory: false,
              size: 4096,
              modified: file.lastModifiedSync(),
            ),
          ],
          destProvider: webdav,
          destPath: '/',
        );

    expect(result.state, TransferState.completed, reason: result.error);
    final stages = published
        .where((progress) => progress.stage != null)
        .toList();
    expect(
      stages.map((progress) => progress.stage),
      containsAllInOrder([
        'WebDAV değişiklikleri yayınlanıyor',
        'WebDAV yüklemesi kontrol ediliyor',
        FileOperationsService.verificationStageLabel,
      ]),
    );
    expect(
      stages.map((progress) => progress.currentFile?.name).toSet(),
      {'a.bin'},
      reason: 'the stage must not replace the file name',
    );
    expect(
      stages.map((progress) => progress.phase),
      containsAllInOrder([TransferPhase.finishing, TransferPhase.verifying]),
      reason: 'each named stage says which phase it belongs to',
    );
    expect(
      published.last.stage,
      isNull,
      reason: 'the final result carries no stale stage',
    );
    expect(published.last.phase, isNull);
    final copyJob = jobs.firstWhere((job) => job.type == OperationType.copy);
    expect(copyJob.sourceProviderId, 'local');
    expect(copyJob.targetProviderId, webdav.profile.id);
  });
}
