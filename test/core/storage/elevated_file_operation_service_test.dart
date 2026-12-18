import 'dart:io';

import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/permissions/elevated_file_operation_service.dart';
import 'package:fir_file_manager/core/storage/permissions/elevated_operation_platform.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('fir_file_manager/elevated_operations_test');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory temporaryDirectory;
  late List<String> invokedOperations;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'fir-elevated-test-',
    );
    invokedOperations = <String>[];
  });

  tearDown(() async {
    messenger.setMockMethodCallHandler(channel, null);
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  test(
    'unsupported platforms do not invoke the native elevation channel',
    () async {
    const service = ElevatedFileOperationService(
        channel: channel,
        platform: const _UnsupportedElevationPlatform(),
      );

      final result = await service.executeAndVerify(
        PermissionRecoveryRequest(
        operation: PermissionRecoveryOperation.delete,
        sourcePaths: <String>[temporaryDirectory.path],
        inaccessiblePaths: <String>[temporaryDirectory.path],
        ),
      );

      expect(result.completed, isFalse);
      expect(invokedOperations, isEmpty);
    },
  );

  test(
    'copy completes after matching logical file-count verification',
    () async {
      final source = Directory(p.join(temporaryDirectory.path, 'source'));
      await source.create();
      await File(p.join(source.path, '.hidden')).writeAsString('hidden');
      await Directory(p.join(source.path, '.hidden-dir')).create();
      await File(
        p.join(source.path, '.hidden-dir', 'data.bin'),
      ).writeAsBytes(<int>[0, 1, 2, 3]);
      final target = p.join(temporaryDirectory.path, 'destination', 'source');

      messenger.setMockMethodCallHandler(channel, (call) async {
        final arguments = call.arguments! as Map<Object?, Object?>;
        final operation = arguments['operation']! as String;
        invokedOperations.add(operation);
        await _executeLocally(arguments);
        return true;
      });

      final result = await const ElevatedFileOperationService(channel: channel)
          .executeAndVerify(
            PermissionRecoveryRequest(
              operation: PermissionRecoveryOperation.copy,
              sourcePaths: <String>[source.path],
              inaccessiblePaths: <String>[source.path],
              destinationPath: p.dirname(target),
              targetPaths: <String>[target],
            ),
          );

      expect(result.completed, isTrue);
      expect(result.verifiedFiles, result.expectedFiles);
      expect(await File(p.join(target, '.hidden')).readAsString(), 'hidden');
      expect(invokedOperations, <String>['copy']);
    },
  );

  test(
    'move keeps source when copied target has a different logical file count',
    () async {
      final source = File(p.join(temporaryDirectory.path, 'move-source.txt'));
      await source.writeAsString('original content');
      final target = p.join(temporaryDirectory.path, 'move-target.txt');

      messenger.setMockMethodCallHandler(channel, (call) async {
        final arguments = call.arguments! as Map<Object?, Object?>;
        final operation = arguments['operation']! as String;
        invokedOperations.add(operation);
        if (operation == 'copy') {
          // Report native success without creating the target. A move must not
          // delete its source until the target's logical file count matches.
        } else {
          await _executeLocally(arguments);
        }
        return true;
      });

      final result = await const ElevatedFileOperationService(channel: channel)
          .executeAndVerify(
            PermissionRecoveryRequest(
              operation: PermissionRecoveryOperation.move,
              sourcePaths: <String>[source.path],
              inaccessiblePaths: <String>[source.path],
              destinationPath: p.dirname(target),
              targetPaths: <String>[target],
            ),
          );

      expect(result.completed, isFalse);
      expect(result.error, contains('mantıksal dosya sayısı'));
      expect(await source.exists(), isTrue);
      expect(invokedOperations, <String>['copy']);
    },
  );

  test('delete and mkdir are verified after the native response', () async {
    final deletedPath = p.join(temporaryDirectory.path, 'delete-me.txt');
    await File(deletedPath).writeAsString('data');
    final createdPath = p.join(temporaryDirectory.path, 'created');

    messenger.setMockMethodCallHandler(channel, (call) async {
      final arguments = call.arguments! as Map<Object?, Object?>;
      invokedOperations.add(arguments['operation']! as String);
      await _executeLocally(arguments);
      return true;
    });

    final service = const ElevatedFileOperationService(channel: channel);
    final deleteResult = await service.executeAndVerify(
      PermissionRecoveryRequest(
        operation: PermissionRecoveryOperation.delete,
        sourcePaths: <String>[deletedPath],
        inaccessiblePaths: <String>[deletedPath],
      ),
    );
    final mkdirResult = await service.executeAndVerify(
      PermissionRecoveryRequest(
        operation: PermissionRecoveryOperation.mkdir,
        sourcePaths: <String>[createdPath],
        inaccessiblePaths: <String>[createdPath],
      ),
    );

    expect(deleteResult.completed, isTrue);
    expect(mkdirResult.completed, isTrue);
    expect(await File(deletedPath).exists(), isFalse);
    expect(await Directory(createdPath).exists(), isTrue);
    expect(invokedOperations, <String>['delete', 'mkdir']);
  });

  test(
    'move is always native copy, count verification, then native delete',
    () async {
      final source = File(p.join(temporaryDirectory.path, 'source.txt'));
      await source.writeAsString('verified move');
      final target = p.join(temporaryDirectory.path, 'target.txt');
      messenger.setMockMethodCallHandler(channel, (call) async {
        final arguments = call.arguments! as Map<Object?, Object?>;
        invokedOperations.add(arguments['operation']! as String);
        await _executeLocally(arguments);
        return true;
      });

      final result = await const ElevatedFileOperationService(channel: channel)
          .executeAndVerify(
            PermissionRecoveryRequest(
              operation: PermissionRecoveryOperation.move,
              sourcePaths: <String>[source.path],
              inaccessiblePaths: <String>[source.path],
              destinationPath: temporaryDirectory.path,
              targetPaths: <String>[target],
            ),
          );

      expect(result.completed, isTrue);
      expect(invokedOperations, <String>['copy', 'delete']);
      expect(await source.exists(), isFalse);
      expect(await File(target).readAsString(), 'verified move');
    },
  );

  test(
    'copy refuses elevation without one explicit target per source',
    () async {
      final source = File(p.join(temporaryDirectory.path, 'source.txt'));
      await source.writeAsString('data');
      messenger.setMockMethodCallHandler(channel, (call) async {
        fail('Native channel must not be called for an ambiguous target.');
      });

      final result = await const ElevatedFileOperationService(channel: channel)
          .executeAndVerify(
            PermissionRecoveryRequest(
              operation: PermissionRecoveryOperation.copy,
              sourcePaths: <String>[source.path],
              inaccessiblePaths: <String>[source.path],
              destinationPath: temporaryDirectory.path,
            ),
          );

      expect(result.completed, isFalse);
      expect(result.error, contains('açık hedef'));
    },
  );
}

class _UnsupportedElevationPlatform implements ElevatedOperationPlatform {
  const _UnsupportedElevationPlatform();

  @override
  bool get supportsElevation => false;
}

Future<void> _executeLocally(Map<Object?, Object?> arguments) async {
  final operation = arguments['operation']! as String;
  final sources = (arguments['sources']! as List<Object?>).cast<String>();
  final targets = (arguments['targets']! as List<Object?>).cast<String>();
  switch (operation) {
    case 'copy':
      for (var index = 0; index < sources.length; index++) {
        await _copyEntity(sources[index], targets[index]);
      }
    case 'delete':
      for (final source in sources) {
        final type = await FileSystemEntity.type(source, followLinks: false);
        if (type == FileSystemEntityType.directory) {
          await Directory(source).delete(recursive: true);
        } else if (type != FileSystemEntityType.notFound) {
          await File(source).delete();
        }
      }
    case 'mkdir':
      for (final source in sources) {
        await Directory(source).create(recursive: true);
      }
    default:
      throw StateError('Unsupported test operation: $operation');
  }
}

Future<void> _copyEntity(String source, String target) async {
  final type = await FileSystemEntity.type(source, followLinks: false);
  if (type == FileSystemEntityType.directory) {
    await Directory(target).create(recursive: true);
    await for (final child in Directory(source).list(followLinks: false)) {
      await _copyEntity(child.path, p.join(target, p.basename(child.path)));
    }
    return;
  }
  await Directory(p.dirname(target)).create(recursive: true);
  await File(source).copy(target);
}
