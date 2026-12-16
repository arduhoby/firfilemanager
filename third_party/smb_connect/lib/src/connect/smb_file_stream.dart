import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:smb_connect/src/connect/smb_file.dart';
import 'package:smb_connect/src/connect/smb_tree.dart';
import 'package:smb_connect/src/connect/impl/smb1/com/smb_com_blank_response.dart';
import 'package:smb_connect/src/connect/impl/smb1/com/smb_com_close.dart';
import 'package:smb_connect/src/connect/impl/smb1/com/smb_com_read_and_x.dart';
import 'package:smb_connect/src/connect/impl/smb1/com/smb_com_read_and_x_response.dart';
import 'package:smb_connect/src/connect/impl/smb2/create/smb2_close_request.dart';
import 'package:smb_connect/src/connect/impl/smb2/create/smb2_close_response.dart';
import 'package:smb_connect/src/connect/impl/smb2/io/smb2_read_request.dart';
import 'package:smb_connect/src/connect/impl/smb2/io/smb2_read_response.dart';
import 'package:smb_connect/src/smb/request_param.dart';
import 'package:smb_connect/src/smb_constants.dart';

const _streamReadBlockSize = 64936;
const _maxPendingSmb2Reads = 4;

Stream<Uint8List> smbOpenRead(
  SmbFile file,
  SmbTree tree,
  Uint8List? fileId,
  int fid,
  int start, [
  int? length,
]) async* {
  final requestedLength = length ?? (file.size - start);
  try {
    if (requestedLength <= 0) return;

    if (tree.transport.isSMB2()) {
      yield* _smb2OpenReadPipelined(
        tree,
        fileId,
        start,
        requestedLength,
      );
      return;
    }

    var position = 0;
    while (position < requestedLength) {
      final readLength = min(_streamReadBlockSize, requestedLength - position);
      final buffer = Uint8List(readLength);
      final read = await smbReadFromFile(
        file,
        tree,
        fileId,
        fid,
        buffer,
        start + position,
        0,
        readLength,
      );
      if (read != readLength) {
        throw StateError(
          'SMB source ended at ${start + position + max(0, read)} bytes; '
          'expected ${start + requestedLength} bytes.',
        );
      }
      position += read;
      yield buffer;
    }
  } finally {
    await smbCloseFile(file, tree, fileId, fid);
  }
}

Stream<Uint8List> _smb2OpenReadPipelined(
  SmbTree tree,
  Uint8List? fileId,
  int start,
  int length,
) async* {
  if (fileId == null) {
    throw StateError('SMB2 read requires a file identifier.');
  }

  var nextOffset = start;
  var remaining = length;
  final pending = <Future<Uint8List>>[];

  try {
    while (remaining > 0 || pending.isNotEmpty) {
      while (remaining > 0 && pending.length < _maxPendingSmb2Reads) {
        final readLength = min(_streamReadBlockSize, remaining);
        final offset = nextOffset;
        final buffer = Uint8List(readLength);
        final request = Smb2ReadRequest(
          tree.config,
          fileId,
          buffer,
          0,
          readLength: readLength,
          offset: offset,
          remainingBytes: remaining - readLength,
        );
        tree.prepare(request);
        pending.add(
          tree.transport.sendrecvPipelined<Smb2ReadResponse>(
            request,
            params: {RequestParam.NO_RETRY},
          ).then((response) {
            if (response.dataLength != readLength) {
              throw StateError(
                'SMB source ended at ${offset + max(0, response.dataLength)} '
                'bytes; expected ${start + length} bytes.',
              );
            }
            return buffer;
          }),
        );
        nextOffset += readLength;
        remaining -= readLength;
      }
      yield await pending.removeAt(0);
    }
  } finally {
    for (final request in pending) {
      try {
        await request;
      } catch (_) {
        // Preserve the first failed read.
      }
    }
  }
}

Future<void> smbCloseFile(
    SmbFile file, SmbTree tree, Uint8List? fileId, int fid) async {
  if (tree.transport.isSMB2()) {
    Smb2CloseRequest closeReq =
        Smb2CloseRequest(tree.config, fileId: fileId, fileName: file.uncPath);
    closeReq.setCloseFlags(Smb2CloseResponse.SMB2_CLOSE_FLAG_POSTQUERY_ATTRIB);
    tree.prepare(closeReq);
    await tree.transport.sendrecv(closeReq, params: {RequestParam.NO_RETRY});
  } else {
    var lastWriteTime = 0;
    var closeReq = SmbComClose(tree.config, fid, lastWriteTime);
    var closeResp = SmbComBlankResponse(tree.config);
    tree.prepare(closeReq);
    await tree.transport.sendrecv(closeReq,
        response: closeResp, params: {RequestParam.NO_RETRY});
  }
}

Future<int> smbReadFromFile(SmbFile file, SmbTree tree, Uint8List? fileId,
    int fid, Uint8List b, int position, int off, int len,
    {bool largeReadX = false}) async {
  int fp = position;
  int start = fp;
  int type = SmbConstants.TYPE_FILESYSTEM; //file.getType();

  SmbComReadAndXResponse response = SmbComReadAndXResponse(tree.config, b, off);
  int r, n;
  int blockSize = 64936;
  // (type == SmbConstants.TYPE_FILESYSTEM) ? readSizeFile : readSize;
  do {
    r = len > blockSize ? blockSize : len;

    // try {
    if (tree.transport.isSMB2()) {
      Smb2ReadRequest request = Smb2ReadRequest(
        tree.config,
        fileId!,
        b,
        off,
        readLength: r,
        offset: type == SmbConstants.TYPE_NAMED_PIPE ? 0 : fp,
        remainingBytes: len - r,
      );
      // request.setOffset(type == SmbConstants.TYPE_NAMED_PIPE ? 0 : fp);
      // request.setReadLength(r);
      // request.setRemainingBytes(len - r);

      // try {
      tree.prepare(request);
      Smb2ReadResponse resp = await tree.transport
          .sendrecv(request, params: {RequestParam.NO_RETRY});
      n = resp.dataLength;
      // } catch (e) {
      //   //SmbException
      //   if (e.getNtStatus() == 0xC0000011) {
      //     // log.debug("Reached end of file", e);
      //     n = -1;
      //   } else {
      //     throw e;
      //   }
      // }
      if (n <= 0) {
        return ((fp - start) > 0 ? fp - start : -1);
      }
      fp += n;
      off += n;
      len -= n;
      continue;
    }

    SmbComReadAndX request =
        SmbComReadAndX(tree.config, fid, fp, r, andx: null);
    if (type == SmbConstants.TYPE_NAMED_PIPE) {
      request.minCount = 1024;
      request.maxCount = 1024;
      request.remaining = 1024;
    } else if (largeReadX) {
      request.maxCount = r & 0xFFFF;
      request.setOpenTimeout((r >> 16) & 0xFFFF);
    }
    tree.prepare(request);
    response = await tree.transport
        .sendrecv(request, response: response, params: {RequestParam.NO_RETRY});
    // th.send(request, response: response, params: {RequestParam.NO_RETRY});
    n = response.getDataLength();
    // } catch (se) {
    //   //SmbException
    //   if (type == SmbConstants.TYPE_NAMED_PIPE &&
    //       se.getNtStatus() == NtStatus.NT_STATUS_PIPE_BROKEN) {
    //     return -1;
    //   }
    //   throw seToIoe(se);
    // }
    if (n <= 0) {
      return ((fp - start) > 0 ? fp - start : -1);
    }
    fp += n;
    len -= n;
    response.adjustOffset(n);
  } while (len > blockSize && n == r);
  // this used to be len > 0, but this is BS:
  // - InputStream.read gives no such guarantee
  // - otherwise the caller would need to figure out the block size, or otherwise might end up with very small
  // reads
  return (fp - start);
}
