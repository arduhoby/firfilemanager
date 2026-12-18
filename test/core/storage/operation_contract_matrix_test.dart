import 'dart:io';

import 'package:fir_file_manager/core/persistence/app_preferences.dart';
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/storage_contract_suite.dart';
import 'mock_storage_provider.dart';

/// Filesystem-backed PathProvider so AppDatabase and settings can load in the
/// test process. This is a harness detail; contract targets stay provider
/// faithful and the mock already existed for in-memory provider behaviour.
class _FakePathProvider extends PathProviderPlatform {
  Directory get root => _root ??= Directory.systemTemp.createTempSync(
    'fir-fm-contract-data-',
  );
  Directory? _root;

  @override
  Future<String?> getApplicationSupportPath() async =>
      '${root.path}${Platform.pathSeparator}application-support';

  @override
  Future<String?> getApplicationDocumentsPath() async =>
      '${root.path}${Platform.pathSeparator}documents';

  @override
  Future<String?> getApplicationCachePath() async =>
      '${root.path}${Platform.pathSeparator}cache';

  @override
  Future<String?> getTemporaryPath() async =>
      '${root.path}${Platform.pathSeparator}tmp';
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The contract verifies copied bytes; enable the persisted verifyCopies
  // preference so FileOperationsService performs real verification.
  SharedPreferences.setMockInitialValues({'settings_verify_copies': true});
  AppPreferences.resetForTesting();
  PathProviderPlatform.instance = _FakePathProvider();
  storageContractSuite('REAL local filesystem', () async {
    final directory = await Directory.systemTemp.createTemp(
      'fir-contract-target-',
    );
    return StorageContractTarget(
      LocalProvider(),
      directory.path,
      dispose: () => directory.delete(recursive: true),
    );
  });
  for (final type in ConnectionType.values.where(
    (type) => type != ConnectionType.local,
  )) {
    storageContractSuite(
      'SIMULATED service routing ${type.name} (not protocol proof)',
      () async {
        return StorageContractTarget(
          MockStorageProvider(
            profile: ConnectionProfile(type: type, name: 'contract'),
          ),
          '/',
        );
      },
    );
  }
}
