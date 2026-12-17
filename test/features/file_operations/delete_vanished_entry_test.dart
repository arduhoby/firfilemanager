import 'package:fir_file_manager/core/settings/settings_provider.dart';
import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

class _StaticSettings extends Settings {
  @override
  SettingsState build() =>
      const SettingsState(loaded: true, verifyCopies: false);
}

/// Behaves like macOS on an exFAT/FAT USB disk, where the system removes the
/// AppleDouble `._name` file together with its file: the first delete also
/// takes [companion] away, and deleting a missing path fails. The plan visits
/// `._.gitignore` first, so `notes.txt` stands in for the companion here.
class _AppleDoubleProvider extends MockStorageProvider {
  _AppleDoubleProvider({this.denied, this.companion});

  final String? denied;
  String? companion;

  @override
  Future<void> delete(String path) async {
    if (path == denied) {
      throw StorageException(
        'Permission denied',
        code: StorageException.accessDenied,
        path: path,
      );
    }
    if (!await exists(path)) {
      throw StorageException(
        'Not found at $path',
        code: StorageException.notFound,
        path: path,
      );
    }
    await super.delete(path);
    final gone = companion;
    companion = null;
    if (gone != null && gone != path) await super.delete(gone);
  }
}

FileEntry _file(String path) => FileEntry(
  name: path.split('/').last,
  path: path,
  isDirectory: false,
  size: 10,
);

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer(
      overrides: [settingsProvider.overrideWith(() => _StaticSettings())],
    );
    addTearDown(container.dispose);
  });

  void addFolder(MockStorageProvider provider) {
    provider.addEntry(
      FileEntry(name: 'backups', path: '/usb/backups', isDirectory: true),
    );
    for (final path in [
      '/usb/backups/.gitignore',
      '/usb/backups/._.gitignore',
      '/usb/backups/notes.txt',
    ]) {
      provider.addEntry(_file(path), content: List<int>.filled(10, 1));
    }
  }

  test('a file the system already removed does not stop the delete', () async {
    final provider = _AppleDoubleProvider(companion: '/usb/backups/notes.txt');
    addFolder(provider);
    final service = container.read(fileOperationsServiceProvider.notifier);

    await service.delete(
      provider: provider,
      entries: [
        FileEntry(name: 'backups', path: '/usb/backups', isDirectory: true),
      ],
    );

    expect(await provider.exists('/usb/backups'), isFalse);
    expect(await provider.exists('/usb/backups/notes.txt'), isFalse);
  });

  test('any other delete error still stops the delete', () async {
    final provider = _AppleDoubleProvider(denied: '/usb/backups/notes.txt');
    addFolder(provider);
    final service = container.read(fileOperationsServiceProvider.notifier);

    await expectLater(
      service.delete(
        provider: provider,
        entries: [
          FileEntry(name: 'backups', path: '/usb/backups', isDirectory: true),
        ],
      ),
      throwsA(isA<Exception>()),
    );
    expect(await provider.exists('/usb/backups/notes.txt'), isTrue);
  });
}
