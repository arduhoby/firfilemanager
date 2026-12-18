import 'dart:convert';
import 'dart:io';

import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/providers/ftp_provider.dart';
import 'package:fir_file_manager/core/storage/providers/sftp_provider.dart';
import 'package:fir_file_manager/core/storage/providers/smb_provider.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_provider.dart';
import 'package:fir_file_manager/core/storage/providers/cloud/nextcloud_provider.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/storage_contract_suite.dart';

/// Explicit opt-in targets only. No saved user connections/credentials are read.
/// Each test creates and deletes only its own UUID child under the configured parent.
void main() {
  final configPath = Platform.environment['FIR_TEST_TARGETS'];
  if (configPath == null || configPath.isEmpty) {
    test(
      'LIVE local/USB/mounted/network targets not configured',
      () {},
      skip:
          'Set FIR_TEST_TARGETS to an explicit test target JSON file. Mock tests are not live evidence.',
    );
    return;
  }
  final targets = jsonDecode(File(configPath).readAsStringSync()) as List;
  if (targets.isEmpty)
    throw StateError('FIR_TEST_TARGETS must contain at least one target.');
  for (final value in targets) {
    final config = Map<String, dynamic>.from(value as Map);
    final kind = config['type'] as String;
    final parent = config['parent'] as String;
    if (parent.isEmpty)
      throw StateError('An explicit test parent is required.');
    final supported = [
      'local',
      'usb',
      'mounted',
      'ftp',
      'ftps',
      'sftp',
      'smb',
      'webdav',
      'nextcloud',
    ];
    if (!supported.contains(kind)) {
      throw StateError(
        'Live adapter $kind is not configured by this runner; do not treat it as passed.',
      );
    }
    String? secret(String key) {
      final name = config[key] as String?;
      if (name == null) return null;
      final value = Platform.environment[name];
      if (value == null || value.isEmpty)
        throw StateError(
          'Required credential environment variable is missing.',
        );
      return value;
    }

    storageContractSuite('LIVE ${config['label'] ?? kind}', () async {
      late StorageProvider provider;
      if (['local', 'usb', 'mounted'].contains(kind)) {
        if (!Directory(parent).isAbsolute ||
            !await Directory(parent).exists()) {
          throw StateError(
            'Local/USB/mounted parent must be an existing absolute directory.',
          );
        }
        provider = LocalProvider();
      } else {
        final type = ConnectionType.values.byName(kind);
        final profile = ConnectionProfile(
          type: type,
          name: 'isolated-contract-test',
          host: config['host'] as String?,
          port: config['port'] as int?,
          username: config['username'] as String?,
          defaultPath: parent,
          authMethod: config['anonymous'] == true
              ? AuthMethod.anonymous
              : AuthMethod.password,
        );
        final password = secret('passwordEnv');
        provider = switch (type) {
          ConnectionType.ftp || ConnectionType.ftps => FtpProvider(
            profile: profile,
            password: password,
          ),
          ConnectionType.sftp => SftpProvider(
            profile: profile,
            password: password,
            privateKey: secret('privateKeyEnv'),
          ),
          ConnectionType.smb => SmbProvider(
            profile: profile,
            password: password,
          ),
          ConnectionType.webdav => WebdavProvider(
            profile: profile,
            password: password,
          ),
          ConnectionType.nextcloud => NextcloudProvider(
            profile,
            password: password,
          ),
          _ => throw StateError('Unsupported live adapter'),
        };
        await provider.connect();
      }
      return StorageContractTarget(provider, parent);
    });
  }
}
