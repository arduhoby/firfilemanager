import 'dart:async';
import 'dart:typed_data';

import 'package:smb_connect/src/exceptions.dart';
import 'package:smb_connect/src/connect/smb_file_stream.dart';
import 'package:smb_connect/src/connect/smb_stream_consumer.dart';
import 'package:smb_connect/src/connect/impl/smb2/io/smb2_write_request.dart';
import 'package:smb_connect/src/connect/impl/smb2/io/smb2_write_response.dart';
import 'package:smb_connect/src/smb/nt_status.dart';
import 'package:smb_connect/src/smb/request_param.dart';

class Smb2StreamConsumer extends SmbStreamConsumer {
  static const _maxPendingWrites = 4;
  final Uint8List fileId;

  Smb2StreamConsumer(super.file, super.tree, this.fileId, super.position);

  @override
  Future<void> addStream(Stream<List<int>> stream) async {
    final batch = BytesBuilder(copy: false);
    final batchSize = SmbStreamConsumer.blockSize * _maxPendingWrites;

    await for (final bytes in stream) {
      batch.add(bytes);
      if (batch.length >= batchSize) {
        await writeToFile(batch.takeBytes());
      }
    }
    if (batch.length > 0) {
      await writeToFile(batch.takeBytes());
    }
  }

  @override
  Future close() async {
    await smbCloseFile(file, tree, fileId, 0);
  }

  @override
  Future writeToFile(List<int> b) async {
    int off = 0;
    int len = b.length;
    // int blockSize = (this.file.getType() == SmbConstants.TYPE_FILESYSTEM)
    //     ? this.writeSizeFile
    //     : this.writeSize;

    while (len > 0) {
      final pending = <Future<(Smb2WriteResponse, int)>>[];
      var batchBytes = 0;
      while (len > 0 && pending.length < _maxPendingWrites) {
        final count = len > SmbStreamConsumer.blockSize
            ? SmbStreamConsumer.blockSize
            : len;
        final request = Smb2WriteRequest(
          tree.config,
          fileId,
          data2: b,
          dataOffset: off,
          dataLength: count,
          offset: position + batchBytes,
          credit: 1,
        );
        tree.prepare(request);
        pending.add(
          tree.transport.sendrecvPipelined<Smb2WriteResponse>(
            request,
            params: {RequestParam.NO_RETRY},
          ).then((response) => (response, count)),
        );
        batchBytes += count;
        off += count;
        len -= count;
      }

      for (final result in await Future.wait(pending)) {
        final (response, expectedCount) = result;
        if (response.status != NtStatus.NT_STATUS_OK) {
          throw SmbException.getMessageByCode(response.status);
        }
        if (response.count != expectedCount) {
          throw SmbException(
            'SMB short write: ${response.count}/$expectedCount',
          );
        }
      }
      position += batchBytes;
    }
  }
}
