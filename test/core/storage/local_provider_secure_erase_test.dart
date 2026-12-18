import 'dart:io';

import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/local_provider.dart';
import 'package:fir_file_manager/core/storage/secure_erase_capable.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late LocalProvider provider;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('ffm_wipe_test_');
    provider = LocalProvider(homePathOverride: tempDir.path);
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  String filePath(String name) =>
      '${tempDir.path}${Platform.pathSeparator}$name';

  test('LocalProvider advertises the in-place secure erase capability',
      () {
    expect(provider, isA<SecureEraseCapable>());
  });

  test('secureErase zeroes the file contents while preserving its size',
      () async {
    final original = List<int>.generate(300 * 1024, (i) => i & 0xff);
    File(filePath('secret.bin')).writeAsBytesSync(original);
    final sizeBefore = File(filePath('secret.bin')).lengthSync();

    final progress =
        await provider.secureErase(filePath('secret.bin')).toList();

    final after = File(filePath('secret.bin')).readAsBytesSync();
    expect(File(filePath('secret.bin')).lengthSync(), sizeBefore);
    expect(after, hasLength(original.length));
    expect(after.every((byte) => byte == 0), isTrue);
    expect(progress.last.state, TransferState.completed);
    expect(progress.last.bytesTransferred, original.length);
  });

  test('secureErase works for files spanning multiple buffers', () async {
    final original = List<int>.filled(3 * 1024 * 1024 + 17, 0xAB);
    File(filePath('multi.bin')).writeAsBytesSync(original);

    final progress =
        await provider.secureErase(filePath('multi.bin')).toList();

    final after = File(filePath('multi.bin')).readAsBytesSync();
    expect(after, hasLength(original.length));
    expect(after.every((byte) => byte == 0), isTrue);
    expect(progress.last.state, TransferState.completed);
    expect(progress.last.bytesTransferred, original.length);
  });

  test('secureErase honours an already-cancelled token without touching data',
      () async {
    File(filePath('keep.bin')).writeAsBytesSync(List<int>.filled(4096, 7));
    final sizeBefore = File(filePath('keep.bin')).lengthSync();
    final token = CancelToken()..cancel();

    final progress =
        await provider.secureErase(filePath('keep.bin'), cancelToken: token)
            .toList();

    expect(progress.last.state, TransferState.cancelled);
    expect(File(filePath('keep.bin')).lengthSync(), sizeBefore);
    expect(File(filePath('keep.bin')).readAsBytesSync().every((b) => b == 7),
        isTrue);
  });

  test('secureErase on an empty file completes with zero bytes transferred',
      () async {
    File(filePath('empty.bin')).writeAsBytesSync(const []);

    final progress = await provider.secureErase(filePath('empty.bin')).toList();

    expect(progress.last.state, TransferState.completed);
    expect(progress.last.bytesTransferred, 0);
  });

  test('secureErase on a missing file surfaces a failed event', () async {
    final progress =
        await provider.secureErase(filePath('missing.bin')).toList();

    expect(progress.last.state, TransferState.failed);
  });
}