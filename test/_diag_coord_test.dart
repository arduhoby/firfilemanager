import 'dart:io';

import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/features/file_operations/archive_service.dart';
import 'package:fir_file_manager/features/file_operations/multi_panel_transfer_coordinator.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_state.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('DIAG compress via MultiPanelTransferCoordinator (one panel)', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final root = await Directory.systemTemp.createTemp('diag-coord-');
    addTearDown(() => root.delete(recursive: true));
    final source = Directory(p.join(root.path, 'source'))..createSync();
    await Directory(p.join(source.path, 'empty-dir')).create();
    await File(p.join(source.path, 'a.txt')).writeAsString('aaaa');
    await File(p.join(source.path, 'b.txt')).writeAsString('bbbb');

    final service = container.read(archiveServiceProvider.notifier);
    final manifest = await service.createManifest(
      entries: [FileEntry(name: 'source', path: source.path, isDirectory: true)],
      sourceProvider: LocalProvider(),
    );
    // ignore: avoid_print
    print('MANIFEST totalFiles=${manifest.totalFiles} totalBytes=${manifest.totalBytes}');

    var firstTargetAttempted = false;
    String? sourceArchivePath;
    final result = await const MultiPanelTransferCoordinator().execute(
      operation: TransferOperation.zip,
      targetPanelIds: const [PanelId('1')],
      transferTarget: (panelId) async {
        TransferProgress? finalProgress;
        if (!firstTargetAttempted) {
          firstTargetAttempted = true;
          await for (final progress in service.compressManifest(
            manifest: manifest,
            destDir: root.path,
            archiveName: 'out',
            format: ArchiveFormat.zip,
          )) {
            // ignore: avoid_print
            print(
              'PROGRESS state=${progress.state} '
              'ver=${progress.verification?.status} '
              'exp=${progress.verification?.expectedFiles} '
              'verf=${progress.verification?.verifiedFiles} '
              'isSuccess=${progress.verification?.isSuccessful} '
              'isFinished=${progress.isFinished}',
            );
            if (progress.isFinished) finalProgress = progress;
          }
          if (finalProgress?.state == TransferState.completed) {
            sourceArchivePath = service.archivePath(
              destinationDirectory: root.path,
              archiveName: 'out',
              format: ArchiveFormat.zip,
            );
          }
        }
        return finalProgress ??
            TransferProgress(
              operation: TransferOperation.zip,
              state: TransferState.failed,
              error: 'Arşiv işlemi nihai sonuç üretmeden tamamlandı.',
            );
      },
      publishFinalProgress: (_) {},
    );
    // ignore: avoid_print
    print(
      'RESULT targets=${result.targets.map((t) => '${t.state}:${t.error ?? ''}').join(' | ')} '
      'successful=${result.isSuccessful}',
    );
  });
}