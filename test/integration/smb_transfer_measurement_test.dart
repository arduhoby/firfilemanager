import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/providers/smb_provider.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

/// Runs only against a deliberately configured SMB test share. It creates and
/// removes one UUID child, and prints source/stream/closed-target measurements.
/// Set FIR_SMB_MEASURE_BYTES=3221225472 for the separate 3 GiB benchmark.
void main() {
  final configPath = Platform.environment['FIR_TEST_TARGETS'];
  if (configPath == null || configPath.isEmpty) {
    test(
      'LIVE SMB transfer measurement not configured',
      () {},
      skip: 'Set FIR_TEST_TARGETS to an explicit SMB test target JSON file.',
    );
    return;
  }

  final configs = (jsonDecode(File(configPath).readAsStringSync()) as List)
      .cast<Map>()
      .map((value) => Map<String, dynamic>.from(value))
      .where((value) => value['type'] == 'smb')
      .toList();
  if (configs.isEmpty) {
    test('LIVE SMB transfer measurement not configured', () {}, skip: 'Add an SMB target.');
    return;
  }

  final config = configs.first;
  final passwordEnv = config['passwordEnv'] as String?;
  final password = passwordEnv == null ? null : Platform.environment[passwordEnv];
  if (passwordEnv != null && (password == null || password.isEmpty)) {
    throw StateError('Required credential environment variable is missing.');
  }
  final parent = config['parent'] as String;
  if (parent.isEmpty) throw StateError('An explicit SMB test parent is required.');
  final payloadBytes =
      int.tryParse(Platform.environment['FIR_SMB_MEASURE_BYTES'] ?? '') ??
      5 * 64 * 1024 + 19;
  if (payloadBytes <= 0) {
    throw StateError('FIR_SMB_MEASURE_BYTES must be a positive byte count.');
  }

  test('SMB to local, local to SMB, and SMB to SMB retain measured bytes', () async {
    final provider = SmbProvider(
      profile: ConnectionProfile(
        type: ConnectionType.smb,
        name: 'smb-transfer-measurement',
        host: config['host'] as String?,
        port: config['port'] as int?,
        username: config['username'] as String?,
        defaultPath: parent,
      ),
      password: password,
    );
    final local = await Directory.systemTemp.createTemp('fir-smb-measure-');
    final root = provider.joinPath(parent, 'fir-smb-measure-${const Uuid().v4()}');
    addTearDown(() async {
      await provider.delete(root);
      await provider.disconnect();
      await local.delete(recursive: true);
    });
    await provider.connect();
    await provider.mkdir(root);

    final expectedDigest = (await sha256.bind(_payload(payloadBytes))).toString();
    final sourcePath = provider.joinPath(root, 'source.bin');
    await _expectCompleted(provider.write(sourcePath, _payload(payloadBytes)));
    expect((await provider.stat(sourcePath)).size, payloadBytes);

    final localTarget = File(p.join(local.path, 'download.bin'));
    final download = await _measure(
      'SMB->local',
      sourceBytes: payloadBytes,
      transfer: () => provider.copy(sourcePath, LocalProvider(), localTarget.path),
      targetBytes: () => localTarget.length(),
    );
    expect(download.streamBytes, payloadBytes);
    expect(await _digest(localTarget), expectedDigest);

    final localSource = File(p.join(local.path, 'upload.bin'));
    final localSink = localSource.openWrite();
    await localSink.addStream(_payload(payloadBytes));
    await localSink.close();
    final uploadPath = provider.joinPath(root, 'upload.bin');
    final upload = await _measure(
      'local->SMB',
      sourceBytes: await localSource.length(),
      transfer: () => LocalProvider().copy(localSource.path, provider, uploadPath),
      targetBytes: () async => (await provider.stat(uploadPath)).size,
    );
    expect(upload.streamBytes, payloadBytes);
    expect(await _digestRemote(provider, uploadPath), expectedDigest);

    final remoteTarget = provider.joinPath(root, 'remote-copy.bin');
    final remote = await _measure(
      'SMB->SMB',
      sourceBytes: (await provider.stat(sourcePath)).size,
      transfer: () => provider.copy(sourcePath, provider, remoteTarget),
      targetBytes: () async => (await provider.stat(remoteTarget)).size,
    );
    expect(remote.streamBytes, payloadBytes);
    expect(await _digestRemote(provider, remoteTarget), expectedDigest);
  });
}

Future<void> _expectCompleted(Stream<TransferProgress> stream) async {
  final updates = await stream.toList();
  expect(updates.last.state, TransferState.completed, reason: updates.last.error);
}

Future<String> _digest(File file) async =>
    (await sha256.bind(file.openRead())).toString();

Stream<Uint8List> _payload(int length) async* {
  const blockSize = 64 * 1024;
  for (var offset = 0; offset < length; offset += blockSize) {
    final chunk = Uint8List(length - offset < blockSize ? length - offset : blockSize);
    for (var index = 0; index < chunk.length; index++) {
      chunk[index] = (offset + index) % 251;
    }
    yield chunk;
  }
}

Future<String> _digestRemote(SmbProvider provider, String path) async {
  final temporary = await Directory.systemTemp.createTemp('fir-smb-digest-');
  try {
    final file = File(p.join(temporary.path, 'payload'));
    await _expectCompleted(provider.copy(path, LocalProvider(), file.path));
    return await _digest(file);
  } finally {
    await temporary.delete(recursive: true);
  }
}

Future<_Measurement> _measure(
  String label, {
  required int sourceBytes,
  required Stream<TransferProgress> Function() transfer,
  required Future<int> Function() targetBytes,
}) async {
  final watch = Stopwatch()..start();
  final updates = await transfer().toList();
  watch.stop();
  expect(updates.last.state, TransferState.completed, reason: updates.last.error);
  final streamBytes = updates
      .where(
        (update) =>
            update.state == TransferState.inProgress ||
            update.state == TransferState.completed,
      )
      .fold(
        0,
        (maximum, update) =>
            update.bytesTransferred > maximum
                ? update.bytesTransferred
                : maximum,
      );
  final closedTargetBytes = await targetBytes();
  final seconds = watch.elapsedMicroseconds / Duration.microsecondsPerSecond;
  final mibPerSecond = seconds == 0
      ? 0.0
      : sourceBytes / (1024 * 1024) / seconds;
  print(
    '$label source=$sourceBytes stream=$streamBytes '
    'targetEOF=$closedTargetBytes elapsedMs=${watch.elapsedMilliseconds} '
    'MiB/s=${mibPerSecond.toStringAsFixed(2)}',
  );
  expect(closedTargetBytes, sourceBytes);
  return _Measurement(streamBytes);
}

class _Measurement {
  const _Measurement(this.streamBytes);
  final int streamBytes;
}
