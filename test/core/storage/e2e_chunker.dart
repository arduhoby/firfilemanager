import 'dart:async';
import 'dart:convert';
import 'dart:io' as io;
import 'dart:math';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:webdav_client/webdav_client.dart' as webdav;

import 'package:fir_file_manager/core/storage/models/connection_profile.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/providers/webdav_provider.dart';

const _host = 'ftp.firdub.com';
const _user = 'firdub';
const _pass = '8255629646Ab;;';
const _testName = 'e2e_chunk_120mb.bin';

Future<io.File> _makeRandom(int mb) async {
  final dir = await io.Directory.systemTemp.createTemp('e2e_');
  final f = io.File(p.join(dir.path, _testName));
  final rnd = Random.secure();
  final sink = f.openWrite();
  const block = 1024 * 1024;
  for (var i = 0; i < mb; i++) {
    final buf = Uint8List.fromList(
      List<int>.generate(block, (_) => rnd.nextInt(256)),
    );
    sink.add(buf);
  }
  await sink.flush();
  await sink.close();
  return f;
}

Future<String> _md5(io.File f) async => _md5Bytes(await f.readAsBytes());
Future<String> _md5Bytes(Uint8List b) async {
  final tmp = io.File('${io.Directory.systemTemp.path}/_md5tmp.bin');
  await tmp.writeAsBytes(b);
  final proc = await io.Process.run('md5', ['-q', tmp.path]);
  await tmp.delete();
  return proc.stdout.toString().trim();
}

Future<void> main() async {
  final src = await _makeRandom(120);
  final srcMd5 = await _md5(src);
  print('SRC md5=$srcMd5 size=${await src.length()}');

  final client = webdav.newClient(
    'https://$_host',
    user: _user,
    password: _pass,
  );
  client.setHeaders({
    'Authorization': 'Basic ${base64Encode(utf8.encode('$_user:$_pass'))}',
  });

  await _cleanupRemoteFamily(client, '/$_testName');

  final provider = WebdavProvider.withClient(
    profile: ConnectionProfile(
      type: ConnectionType.webdav,
      name: 'e2e',
      host: _host,
      username: _user,
    ),
    password: _pass,
    client: client,
    chunkSize: 95 * 1024 * 1024,
  );
  await provider.connect();

  // 1) UPLOAD (auto-chunk)
  print('--- UPLOAD (write) ---');
  final w = provider.write('/$_testName', src.openRead());
  await for (final prog in w) {
    if (prog.state == TransferState.failed) {
      print('UPLOAD FAILED: ${prog.error}');
      io.exitCode = 1;
      return;
    }
    if (prog.state == TransferState.completed) {
      print('UPLOAD completed bytes=${prog.bytesTransferred}');
    }
  }

  // 2) Verify parts exist on server
  final remoteDir = (await client.readDir('/'))
      .where(
        (e) =>
            p.basename(e.path!) == _testName ||
            p.basename(e.path!).startsWith('$_testName.part'),
      )
      .toList();
  print('--- SERVER PARTS ---');
  for (final e in remoteDir) {
    print('  ${e.path}  size=${e.size}');
  }
  final partCount = remoteDir
      .where((e) => p.basename(e.path!).contains('.part'))
      .length;
  print('part count = $partCount');

  // 3) REASSEMBLE: download parts in order and concat
  print('--- REASSEMBLE (read logic) ---');
  final out = io.File('${src.parent.path}/reassembled_$_testName');
  final sink = out.openWrite();
  if (partCount > 1) {
    for (var i = 1; i <= partCount; i++) {
      final partPath = _partPath(_testName, i);
      final tmp = io.File('${io.Directory.systemTemp.path}/pull_$i');
      await client.read2File(partPath, tmp.path);
      sink.add(await tmp.readAsBytes());
      await tmp.delete();
    }
  } else {
    final tmp = io.File('${io.Directory.systemTemp.path}/pull_full');
    await client.read2File('/$_testName', tmp.path);
    sink.add(await tmp.readAsBytes());
    await tmp.delete();
  }
  await sink.flush();
  await sink.close();

  final reMd5 = await _md5(out);
  print('REASSEMBLED md5=$reMd5');

  // 4) CLEANUP
  await client.remove('/$_testName');
  for (var i = 1; i <= partCount; i++) {
    try {
      await client.remove(_partPath(_testName, i));
    } catch (_) {}
  }
  print('cleanup done');

  if (srcMd5 == reMd5) {
    print('RESULT: PASS ✅  (120MB chunked upload + reassemble verified)');
  } else {
    print('RESULT: FAIL ❌');
    io.exitCode = 1;
  }
}

String _partPath(String basePath, int partNumber) {
  final dir = p.dirname(basePath);
  final name = p.basename(basePath);
  final num = partNumber.toString().padLeft(4, '0');
  return p.join(dir, '$name.part$num');
}

Future<void> _cleanupRemoteFamily(webdav.Client client, String path) async {
  final dir = p.dirname(path);
  final base = p.basename(path);
  final entries = await client.readDir(dir);
  for (final e in entries) {
    final name = p.basename(e.path ?? '');
    if (name == base || name.startsWith('$base.part')) {
      try {
        await client.remove(e.path!);
      } catch (_) {}
    }
  }
}
