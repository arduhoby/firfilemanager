import 'dart:io';

import 'package:fir_file_manager/core/storage/inventory/folder_properties_service.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('fir_file_manager/folder_properties_test');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory temporaryDirectory;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'fir-folder-properties-',
    );
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  test('uses canonical hidden inventory and native allocated size', () async {
    await Directory(p.join(temporaryDirectory.path, '.git')).create();
    await File(
      p.join(temporaryDirectory.path, '.git', 'config'),
    ).writeAsString('1234');
    await File(p.join(temporaryDirectory.path, '.env')).writeAsString('12');
    await File(
      p.join(temporaryDirectory.path, 'visible.txt'),
    ).writeAsString('123');
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'allocatedSize');
      expect(
        (call.arguments as Map<Object?, Object?>)['path'],
        temporaryDirectory.path,
      );
      return 8192;
    });

    final result = await const FolderPropertiesService(
      channel: channel,
    ).inspect(provider: LocalProvider(), path: temporaryDirectory.path);

    expect(result.inventory.fileCount, 3);
    expect(result.inventory.directoryCount, 1);
    expect(result.inventory.hiddenCount, 2);
    expect(result.inventory.totalLogicalBytes, 9);
    expect(result.allocatedBytes, 8192);
    expect(result.root.isDirectory, isTrue);
    expect(result.changed, isNotNull);
    expect(result.accessed, isNotNull);
  });
}
