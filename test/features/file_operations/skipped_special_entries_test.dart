// Copying a large folder to SMB or WebDAV stopped on the first symbolic link
// (those servers cannot hold one) or on a Unix socket such as git's
// `.git/fsmonitor--daemon.ipc` (it cannot be read like a file). Finder skips
// such entries; the copy now does the same and names them when it finishes.
import 'dart:io';

import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

class _Verifying extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: true);
}

void main() {
  late Directory temporary;
  late Directory folder;
  late ServerSocket socket;

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('fir-skip-');
    folder = Directory('${temporary.path}/klasor')..createSync();
    File('${folder.path}/a.txt').writeAsStringSync('veri');
    Link('${folder.path}/kisayol').createSync('a.txt');
    Directory('${folder.path}/.git').createSync();
    socket = await ServerSocket.bind(
      InternetAddress(
        '${folder.path}/.git/fsmonitor--daemon.ipc',
        type: InternetAddressType.unix,
      ),
      0,
    );
  });

  tearDown(() async {
    await socket.close();
    await temporary.delete(recursive: true);
  });

  Future<(TransferProgress, MockStorageProvider)> copyFolder({
    bool move = false,
  }) async {
    final container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(_Verifying.new)],
    );
    addTearDown(container.dispose);
    final service = container.read(fileOperationsServiceProvider.notifier);
    final destination = MockStorageProvider(
      supportedCapabilities: ProviderCapability.values.toSet()
        ..remove(ProviderCapability.symlinks),
    );
    final entries = [
      FileEntry(name: 'klasor', path: folder.path, isDirectory: true),
    ];
    final result = move
        ? await service.move(
            sourceProvider: LocalProvider(),
            entries: entries,
            destProvider: destination,
            destPath: '/hedef',
          )
        : await service.copy(
            sourceProvider: LocalProvider(),
            entries: entries,
            destProvider: destination,
            destPath: '/hedef',
          );
    return (result, destination);
  }

  test('links and sockets are skipped and named, the rest is copied', () async {
    final (result, destination) = await copyFolder();

    expect(result.state, TransferState.completed, reason: result.error);
    expect(await destination.exists('/hedef/klasor/a.txt'), isTrue);
    expect(await destination.exists('/hedef/klasor/kisayol'), isFalse);
    expect(
      await destination.exists('/hedef/klasor/.git/fsmonitor--daemon.ipc'),
      isFalse,
    );
    final detail = result.verification?.detail ?? '';
    expect(detail, contains('2 öğe atlandı'));
    expect(detail, contains('kisayol'));
    expect(detail, contains('fsmonitor--daemon.ipc'));
  });

  test(
    'a move stops before copying, so nothing is lost with the source',
    () async {
      final (result, destination) = await copyFolder(move: true);

      expect(result.state, TransferState.failed);
      expect(result.error, contains('taşınamaz'));
      expect(await destination.exists('/hedef/klasor/a.txt'), isFalse);
      expect(File('${folder.path}/a.txt').existsSync(), isTrue);
      expect(
        FileSystemEntity.typeSync('${folder.path}/kisayol', followLinks: false),
        FileSystemEntityType.link,
      );
    },
  );
}
