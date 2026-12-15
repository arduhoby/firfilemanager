import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'models/connection_profile.dart';
import 'models/file_entry.dart';
import 'models/transfer_progress.dart';
import 'storage_provider.dart';
import 'multipart_merge_readme.dart';

/// Adds explicit .partNNNN transfer behavior around any writable provider.
///
/// The wrapped provider still owns protocol details. This adapter owns the
/// logical multipart contract used by copy, move, sync and verification.
class ManualMultipartProvider implements StorageProvider {
  ManualMultipartProvider({
    required StorageProvider delegate,
    required int partSizeBytes,
  }) : _delegate = delegate,
       _partSizeBytes = partSizeBytes;

  final StorageProvider _delegate;
  final int _partSizeBytes;

  StorageProvider get delegate => _delegate;

  static const String _unixScriptName = 'birlestir.sh';
  static const String _windowsScriptName = 'birlestir.ps1';

  static const String _unixMergeScript = r'''#!/bin/sh
# Fir File Manager multipart merge helper (macOS / Linux)
# Usage: sh birlestir.sh "dosya-adi"
set -eu
base="${1-}"
if [ -z "$base" ] || [ "$(basename "$base")" != "$base" ]; then
  echo "Kullanim: sh birlestir.sh \"dosya-adi\"" >&2
  exit 64
fi
directory=$(CDPATH= cd "$(dirname "$0")" && pwd)
output="$directory/$base"
temporary="$directory/.$base.fir-merging.$$"
cleanup() { rm -f "$temporary"; }
trap cleanup 0 HUP INT TERM
[ ! -e "$output" ] || { echo "Hata: hedef dosya zaten var: $output" >&2; exit 17; }
: > "$temporary"
index=1
count=0
while :; do
  suffix=$(printf '%04d' "$index")
  part="$directory/$base.part$suffix"
  [ -f "$part" ] || break
  cat "$part" >> "$temporary"
  count=$index
  index=$((index + 1))
done
[ "$count" -gt 0 ] || { echo "Hata: $base.part0001 bulunamadi." >&2; exit 2; }
actual=0
for candidate in "$directory/$base".part????; do
  [ -f "$candidate" ] || continue
  actual=$((actual + 1))
done
[ "$actual" -eq "$count" ] || { echo "Hata: eksik veya gecersiz parca dizisi var." >&2; exit 3; }
mv "$temporary" "$output"
trap - 0
echo "Tamamlandi: $output"
echo "Birlestirilen parca sayisi: $count"
echo "Parcalar silinmedi; sonucu kontrol ettikten sonra elle silebilirsiniz."
''';

  static const String _windowsMergeScript =
      r'''# Fir File Manager multipart merge helper (Windows PowerShell)
# Usage: .\birlestir.ps1 -DosyaAdi "dosya-adi"
param([Parameter(Mandatory = $true)][string]$DosyaAdi)
$ErrorActionPreference = 'Stop'
if ([System.IO.Path]::GetFileName($DosyaAdi) -ne $DosyaAdi) { throw 'DosyaAdi yalnizca dosya adi olmali.' }
$directory = $PSScriptRoot
$output = Join-Path $directory $DosyaAdi
$temporary = Join-Path $directory ('.{0}.fir-merging-{1}' -f $DosyaAdi, $PID)
if (Test-Path -LiteralPath $output) { throw "Hedef dosya zaten var: $output" }
$parts = Get-ChildItem -LiteralPath $directory -File | Where-Object { $_.Name -match ('^{0}\.part\d{{4}}$' -f [regex]::Escape($DosyaAdi)) } | Sort-Object Name
if ($parts.Count -eq 0) { throw "$DosyaAdi.part0001 bulunamadi." }
for ($index = 0; $index -lt $parts.Count; $index++) {
  $expectedNumber = '{0:D4}' -f ($index + 1)
  if ($parts[$index].Name -ne "$DosyaAdi.part$expectedNumber") { throw 'Eksik veya gecersiz parca dizisi var.' }
}
try {
  $out = [System.IO.File]::Open($temporary, [System.IO.FileMode]::CreateNew)
  try { foreach ($part in $parts) { $input = [System.IO.File]::OpenRead($part.FullName); try { $input.CopyTo($out) } finally { $input.Dispose() } } } finally { $out.Dispose() }
  Move-Item -LiteralPath $temporary -Destination $output
  Write-Host "Tamamlandi: $output"
  Write-Host ("Birlestirilen parca sayisi: {0}" -f $parts.Count)
  Write-Host 'Parcalar silinmedi; sonucu kontrol ettikten sonra elle silebilirsiniz.'
} finally { if (Test-Path -LiteralPath $temporary) { Remove-Item -LiteralPath $temporary -Force } }
''';

  @override
  ConnectionProfile? get profile => _delegate.profile;

  @override
  String get displayName => _delegate.displayName;

  @override
  bool get isConnected => _delegate.isConnected;

  @override
  Stream<bool> get connectionStateChanges => _delegate.connectionStateChanges;

  @override
  Future<void> connect() => _delegate.connect();

  @override
  Future<void> disconnect() => _delegate.disconnect();

  @override
  Future<List<FileEntry>> list(String path, [ListOptions? options]) async {
    final entries = await _delegate.list(path, options);
    return _collapseMultipartEntries(entries);
  }

  @override
  Future<FileEntry> stat(String path) async {
    try {
      return await _delegate.stat(path);
    } on StorageException catch (error) {
      if (error.code != StorageException.notFound) rethrow;
    }
    final parts = await _partsFor(path);
    if (parts.length < 2) {
      throw StorageException(
        'Not found',
        code: StorageException.notFound,
        path: path,
      );
    }
    return FileEntry(
      name: basename(path),
      path: normalizePath(path),
      isDirectory: false,
      size: parts.fold<int>(0, (sum, part) => sum + part.size),
      modified: parts
          .map((part) => part.modified)
          .whereType<DateTime>()
          .fold<DateTime?>(null, (latest, value) {
            if (latest == null || value.isAfter(latest)) return value;
            return latest;
          }),
    );
  }

  @override
  Stream<TransferProgress> read(
    String path, {
    CancelToken? cancelToken,
  }) async* {
    yield* _delegate.read(path, cancelToken: cancelToken);
  }

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    if (_partSizeBytes <= 0) {
      yield* _delegate.write(path, data, cancelToken: cancelToken);
      return;
    }

    Directory? tempDir;
    final parts = <File>[];
    final uploaded = <String>[];
    var totalBytes = 0;
    try {
      tempDir = await Directory.systemTemp.createTemp('fir-multipart-');
      var partNumber = 1;
      var partBytes = 0;
      var partFile = File(p.join(tempDir.path, _partFileName(partNumber)));
      var sink = partFile.openWrite();

      Future<void> rotatePart() async {
        await sink.flush();
        await sink.close();
        parts.add(partFile);
        partNumber++;
        partBytes = 0;
        partFile = File(p.join(tempDir!.path, _partFileName(partNumber)));
        sink = partFile.openWrite();
      }

      await for (final chunk in data) {
        if (cancelToken?.isCancelled ?? false) {
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.cancelled,
            bytesTransferred: totalBytes,
          );
          return;
        }
        var offset = 0;
        while (offset < chunk.length) {
          if (partBytes == _partSizeBytes) await rotatePart();
          final room = _partSizeBytes - partBytes;
          final count = (chunk.length - offset).clamp(0, room).toInt();
          sink.add(chunk.sublist(offset, offset + count));
          offset += count;
          partBytes += count;
          totalBytes += count;
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.inProgress,
            bytesTransferred: totalBytes,
            totalBytes: totalBytes,
          );
        }
      }
      await sink.flush();
      await sink.close();
      parts.add(partFile);

      if (parts.length == 1) {
        yield* _delegate.write(
          path,
          parts.single.openRead(),
          cancelToken: cancelToken,
        );
        return;
      }

      final normalizedPath = normalizePath(path);
      final oldFamily = await _familyPaths(normalizedPath);
      for (final oldPath in oldFamily) {
        await _deleteBestEffort(oldPath);
      }

      var uploadedBytes = 0;
      for (var index = 0; index < parts.length; index++) {
        if (cancelToken?.isCancelled ?? false) {
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.cancelled,
            bytesTransferred: uploadedBytes,
            totalBytes: totalBytes,
          );
          return;
        }
        final partPath = _partPath(normalizedPath, index + 1);
        var lastPartBytes = 0;
        await for (final progress in _delegate.write(
          partPath,
          parts[index].openRead(),
          cancelToken: cancelToken,
        )) {
          if (progress.state == TransferState.failed ||
              progress.state == TransferState.cancelled) {
            // The delegate may have created partPath before reporting failure.
            // It is not in uploaded yet, so clean it explicitly.
            await _deleteBestEffort(partPath);
            yield progress.copyWith(
              operation: TransferOperation.write,
              bytesTransferred: uploadedBytes + progress.bytesTransferred,
              totalBytes: totalBytes,
            );
            return;
          }
          lastPartBytes = progress.bytesTransferred;
          yield progress.copyWith(
            operation: TransferOperation.write,
            bytesTransferred: uploadedBytes + lastPartBytes,
            totalBytes: totalBytes,
          );
        }
        uploadedBytes += await parts[index].length();
        uploaded.add(partPath);
      }

      await _publishMergeScript(
        dirname(normalizedPath),
        _unixScriptName,
        _unixMergeScript,
        cancelToken,
      );
      await _publishMergeScript(
        dirname(normalizedPath),
        _windowsScriptName,
        _windowsMergeScript,
        cancelToken,
      );
      await _publishMergeScript(
        dirname(normalizedPath),
        'birlestir_README.txt',
        multipartMergeReadme,
        cancelToken,
      );

      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.completed,
        bytesTransferred: totalBytes,
        totalBytes: totalBytes,
      );
    } catch (error) {
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.cancelled,
          bytesTransferred: totalBytes,
          totalBytes: totalBytes,
        );
        return;
      }
      for (final path in uploaded) {
        await _deleteBestEffort(path);
      }
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: error.toString(),
        totalBytes: totalBytes,
      );
    } finally {
      if (tempDir != null && await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  }

  /// Prepares visible sibling parts beside a local source before uploading.
  /// Source parts are removed only after every part and helper file succeeds.
  Stream<TransferProgress> writeFromLocalFile(
    String sourcePath,
    String destinationPath, {
    CancelToken? cancelToken,
  }) async* {
    final source = File(sourcePath);
    final sourceBefore = await source.stat();
    if (sourceBefore.size <= _partSizeBytes) {
      yield* _delegate.write(
        destinationPath,
        source.openRead(),
        cancelToken: cancelToken,
      );
      return;
    }

    final parts = <File>[];
    final uploaded = <String>[];
    IOSink? sink;
    var completed = false;
    var preparedBytes = 0;
    try {
      var partNumber = 1;
      var partBytes = 0;
      File partFile() =>
          File('$sourcePath.part${partNumber.toString().padLeft(4, '0')}');
      var currentPart = partFile();
      if (await currentPart.exists()) {
        throw StateError('Kaynak parça zaten var: ${currentPart.path}');
      }
      await currentPart.create(exclusive: true);
      sink = currentPart.openWrite();

      Future<void> rotatePart() async {
        await sink!.flush();
        await sink!.close();
        parts.add(currentPart);
        partNumber++;
        partBytes = 0;
        currentPart = partFile();
        if (await currentPart.exists()) {
          throw StateError('Kaynak parça zaten var: ${currentPart.path}');
        }
        await currentPart.create(exclusive: true);
        sink = currentPart.openWrite();
      }

      await for (final chunk in source.openRead()) {
        if (cancelToken?.isCancelled ?? false) {
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.cancelled,
            bytesTransferred: preparedBytes,
            totalBytes: sourceBefore.size,
          );
          return;
        }
        var offset = 0;
        while (offset < chunk.length) {
          if (partBytes == _partSizeBytes) await rotatePart();
          final count = (chunk.length - offset)
              .clamp(0, _partSizeBytes - partBytes)
              .toInt();
          sink!.add(chunk.sublist(offset, offset + count));
          offset += count;
          partBytes += count;
          preparedBytes += count;
        }
        yield TransferProgress(
          operation: TransferOperation.write,
          state: TransferState.inProgress,
          bytesTransferred: preparedBytes,
          totalBytes: sourceBefore.size,
        );
      }
      await sink!.flush();
      await sink!.close();
      sink = null;
      parts.add(currentPart);

      final sourceAfter = await source.stat();
      if (sourceAfter.size != sourceBefore.size ||
          sourceAfter.modified != sourceBefore.modified) {
        throw StateError('Source file changed while splitting.');
      }

      final normalizedPath = normalizePath(destinationPath);
      for (final oldPath in await _familyPaths(normalizedPath)) {
        await _deleteBestEffort(oldPath);
      }

      var uploadedBytes = 0;
      for (var index = 0; index < parts.length; index++) {
        final remotePart = _partPath(normalizedPath, index + 1);
        await for (final progress in _delegate.write(
          remotePart,
          parts[index].openRead(),
          cancelToken: cancelToken,
        )) {
          if (progress.state == TransferState.failed) {
            await _deleteBestEffort(remotePart);
            throw StateError(
              progress.error ?? 'Parça yüklenemedi: $remotePart',
            );
          }
          if (progress.state == TransferState.cancelled) {
            yield progress.copyWith(
              bytesTransferred: uploadedBytes + progress.bytesTransferred,
              totalBytes: sourceBefore.size,
            );
            return;
          }
          yield progress.copyWith(
            bytesTransferred: uploadedBytes + progress.bytesTransferred,
            totalBytes: sourceBefore.size,
          );
        }
        uploadedBytes += await parts[index].length();
        uploaded.add(remotePart);
      }

      final remoteDirectory = dirname(normalizedPath);
      await _publishMergeScript(
        remoteDirectory,
        _unixScriptName,
        _unixMergeScript,
        cancelToken,
      );
      await _publishMergeScript(
        remoteDirectory,
        _windowsScriptName,
        _windowsMergeScript,
        cancelToken,
      );
      await _publishMergeScript(
        remoteDirectory,
        'birlestir_README.txt',
        multipartMergeReadme,
        cancelToken,
      );
      completed = true;
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.completed,
        bytesTransferred: sourceBefore.size,
        totalBytes: sourceBefore.size,
      );
    } catch (error) {
      for (final remotePart in uploaded) {
        await _deleteBestEffort(remotePart);
      }
      yield TransferProgress(
        operation: TransferOperation.write,
        state: TransferState.failed,
        error: error.toString(),
        bytesTransferred: preparedBytes,
        totalBytes: sourceBefore.size,
      );
    } finally {
      await sink?.close();
      if (completed) {
        for (final part in parts) {
          if (await part.exists()) await part.delete();
        }
      }
    }
  }

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    final parts = await _partsFor(sourcePath);
    if (parts.length < 2) {
      yield* _delegate.copy(
        sourcePath,
        destProvider,
        destPath,
        options: options,
        cancelToken: cancelToken,
      );
      return;
    }

    Directory? tempDir;
    var bytesTransferred = 0;
    try {
      tempDir = await Directory.systemTemp.createTemp('fir-multipart-read-');
      final combined = File(p.join(tempDir.path, 'combined'));
      final output = combined.openWrite();
      try {
        for (final part in parts) {
          if (cancelToken?.isCancelled ?? false) {
            yield TransferProgress(
              operation: TransferOperation.copy,
              state: TransferState.cancelled,
              bytesTransferred: bytesTransferred,
            );
            return;
          }
          final partFile = File(
            p.join(tempDir.path, 'part-${part.number.toString()}'),
          );
          var completed = false;
          await for (final progress in _delegate.copy(
            part.path,
            _LocalProviderForMultipart(),
            partFile.path,
            cancelToken: cancelToken,
          )) {
            if (progress.state == TransferState.failed) {
              throw StateError(progress.error ?? 'Multipart part read failed.');
            }
            if (progress.state == TransferState.cancelled) {
              yield progress.copyWith(operation: TransferOperation.copy);
              return;
            }
            if (progress.state == TransferState.completed) completed = true;
          }
          if (!completed) {
            throw StateError('Multipart part read did not complete.');
          }
          await output.addStream(partFile.openRead());
          bytesTransferred += await partFile.length();
          await partFile.delete();
        }
      } finally {
        await output.close();
      }

      await for (final progress in destProvider.write(
        destPath,
        combined.openRead(),
        cancelToken: cancelToken,
      )) {
        yield progress.copyWith(
          operation: TransferOperation.copy,
          totalBytes: bytesTransferred,
        );
      }
    } catch (error) {
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.cancelled,
        );
        return;
      }
      yield TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.failed,
        error: error.toString(),
      );
    } finally {
      if (tempDir != null && await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    }
  }

  @override
  Future<void> move(String sourcePath, String destPath) async {
    final parts = await _partsFor(sourcePath);
    if (parts.length < 2) {
      await _delegate.move(sourcePath, destPath);
      return;
    }
    for (final part in parts) {
      await _delegate.move(part.path, _partPath(destPath, part.number));
    }
  }

  @override
  Future<void> rename(String path, String newName) =>
      move(path, joinPath(dirname(path), newName));

  @override
  Future<void> delete(String path) async {
    final family = await _familyPaths(path);
    if (family.isEmpty) {
      await _delegate.delete(path);
      return;
    }
    for (final item in family) {
      await _delegate.delete(item);
    }
  }

  @override
  Future<void> mkdir(String path) => _delegate.mkdir(path);

  @override
  Future<bool> exists(String path) async {
    if (await _delegate.exists(path)) return true;
    return (await _partsFor(path)).length >= 2;
  }

  @override
  Future<String> get homePath => _delegate.homePath;

  @override
  Future<DiskSpaceInfo?> getDiskSpaceInfo(String path) =>
      _delegate.getDiskSpaceInfo(path);

  @override
  String normalizePath(String path) => _delegate.normalizePath(path);

  @override
  String joinPath(String parent, String child) =>
      _delegate.joinPath(parent, child);

  @override
  String basename(String path) => _delegate.basename(path);

  @override
  String dirname(String path) => _delegate.dirname(path);

  @override
  Future<List<FileEntry>> search(
    String path,
    String query, {
    bool recursive = false,
  }) => _delegate.search(path, query, recursive: recursive);

  @override
  bool supports(ProviderCapability capability) =>
      _delegate.supports(capability);

  List<FileEntry> _collapseMultipartEntries(List<FileEntry> entries) {
    final families = <String, List<FileEntry>>{};
    final ordinary = <FileEntry>[];
    var hasMultipart = false;

    for (final entry in entries) {
      final match = _partMatch(entry.name);
      if (match == null || entry.isDirectory) {
        ordinary.add(entry);
        continue;
      }
      hasMultipart = true;
      families.putIfAbsent(match.base, () => []).add(entry);
    }

    if (hasMultipart) {
      ordinary.removeWhere(
        (entry) =>
            entry.name == _unixScriptName || entry.name == _windowsScriptName,
      );
    }

    for (final family in families.entries) {
      final parts = family.value
        ..sort(
          (left, right) => _partMatch(
            left.name,
          )!.number.compareTo(_partMatch(right.name)!.number),
        );
      if (!_isContiguous(parts)) {
        ordinary.addAll(parts);
        continue;
      }
      ordinary.add(
        FileEntry(
          name: family.key,
          path: joinPath(dirname(parts.first.path), family.key),
          isDirectory: false,
          size: parts.fold<int>(0, (sum, part) => sum + part.size),
          modified: parts
              .map((part) => part.modified)
              .whereType<DateTime>()
              .fold<DateTime?>(null, (latest, value) {
                if (latest == null || value.isAfter(latest)) return value;
                return latest;
              }),
        ),
      );
    }

    ordinary.sort((left, right) => left.name.compareTo(right.name));
    return ordinary;
  }

  Future<List<_MultipartPart>> _partsFor(String path) async {
    final normalized = normalizePath(path);
    final parent = dirname(normalized);
    final base = _partMatch(basename(normalized))?.base ?? basename(normalized);
    final entries = await _delegate.list(
      parent,
      const ListOptions(showHidden: true),
    );
    final parts = <_MultipartPart>[];
    for (final entry in entries) {
      final match = _partMatch(entry.name);
      if (match == null || match.base != base || entry.isDirectory) continue;
      parts.add(
        _MultipartPart(
          number: match.number,
          path: entry.path,
          size: entry.size,
          modified: entry.modified,
        ),
      );
    }
    parts.sort((left, right) => left.number.compareTo(right.number));
    if (!_numbersAreContiguous(parts.map((part) => part.number))) {
      return const [];
    }
    return parts;
  }

  Future<List<String>> _familyPaths(String path) async {
    final normalized = normalizePath(path);
    final result = <String>[];
    if (await _delegate.exists(normalized)) result.add(normalized);
    result.addAll((await _partsFor(normalized)).map((part) => part.path));
    return result;
  }

  Future<void> _publishMergeScript(
    String directory,
    String name,
    String content,
    CancelToken? cancelToken,
  ) async {
    await for (final progress in _delegate.write(
      joinPath(directory, name),
      Stream<List<int>>.value(content.codeUnits),
      cancelToken: cancelToken,
    )) {
      if (progress.state == TransferState.failed) {
        throw StateError(
          progress.error ?? 'Merge script could not be uploaded.',
        );
      }
      if (progress.state == TransferState.cancelled) {
        throw StateError('Merge script upload was cancelled.');
      }
    }
  }

  Future<void> _deleteBestEffort(String path) async {
    try {
      await _delegate.delete(path);
    } catch (_) {
      // Cleanup must not hide the original transfer error.
    }
  }

  String _partFileName(int number) =>
      'part${number.toString().padLeft(4, '0')}';

  String _partPath(String path, int number) =>
      '$path.part${number.toString().padLeft(4, '0')}';

  _PartName? _partMatch(String name) {
    final match = RegExp(r'^(.*)\.part(\d{4})$').firstMatch(name);
    if (match == null) return null;
    return _PartName(match.group(1)!, int.parse(match.group(2)!));
  }

  bool _isContiguous(List<FileEntry> entries) => _numbersAreContiguous(
    entries.map((entry) => _partMatch(entry.name)!.number),
  );

  bool _numbersAreContiguous(Iterable<int> numbers) {
    final sorted = numbers.toList()..sort();
    if (sorted.length < 2) return false;
    for (var index = 0; index < sorted.length; index++) {
      if (sorted[index] != index + 1) return false;
    }
    return true;
  }
}

class _PartName {
  const _PartName(this.base, this.number);

  final String base;
  final int number;
}

class _MultipartPart {
  const _MultipartPart({
    required this.number,
    required this.path,
    required this.size,
    this.modified,
  });

  final int number;
  final String path;
  final int size;
  final DateTime? modified;
}

class _LocalProviderForMultipart implements StorageProvider {
  @override
  ConnectionProfile? get profile => null;

  @override
  String get displayName => 'Local';

  @override
  bool get isConnected => true;

  @override
  Stream<bool> get connectionStateChanges => const Stream.empty();

  @override
  Future<void> connect() async {}

  @override
  Future<void> disconnect() async {}

  @override
  Future<List<FileEntry>> list(String path, [ListOptions? options]) async =>
      throw UnimplementedError();

  @override
  Future<FileEntry> stat(String path) async {
    final file = File(path);
    final stat = await file.stat();
    return FileEntry(
      name: basename(path),
      path: path,
      isDirectory: false,
      size: stat.size,
      modified: stat.modified,
    );
  }

  @override
  Stream<TransferProgress> read(
    String path, {
    CancelToken? cancelToken,
  }) async* {
    final file = File(path);
    final total = await file.length();
    var transferred = 0;
    await for (final chunk in file.openRead()) {
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.read,
          state: TransferState.cancelled,
        );
        return;
      }
      transferred += chunk.length;
      yield TransferProgress(
        operation: TransferOperation.read,
        state: TransferState.inProgress,
        bytesTransferred: transferred,
        totalBytes: total,
      );
    }
    yield TransferProgress(
      operation: TransferOperation.read,
      state: TransferState.completed,
      bytesTransferred: total,
      totalBytes: total,
    );
  }

  @override
  Stream<TransferProgress> write(
    String path,
    Stream<List<int>> data, {
    CancelToken? cancelToken,
  }) async* {
    final file = File(path);
    await file.parent.create(recursive: true);
    final sink = file.openWrite();
    var transferred = 0;
    try {
      await for (final chunk in data) {
        if (cancelToken?.isCancelled ?? false) {
          yield TransferProgress(
            operation: TransferOperation.write,
            state: TransferState.cancelled,
          );
          return;
        }
        sink.add(chunk);
        transferred += chunk.length;
      }
      await sink.flush();
    } finally {
      await sink.close();
    }
    yield TransferProgress(
      operation: TransferOperation.write,
      state: TransferState.completed,
      bytesTransferred: transferred,
      totalBytes: transferred,
    );
  }

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    yield* destProvider.write(
      destPath,
      File(sourcePath).openRead(),
      cancelToken: cancelToken,
    );
  }

  @override
  Future<void> move(String sourcePath, String destPath) async =>
      File(sourcePath).rename(destPath);

  @override
  Future<void> rename(String path, String newName) =>
      move(path, joinPath(dirname(path), newName));

  @override
  Future<void> delete(String path) => File(path).delete();

  @override
  Future<void> mkdir(String path) => Directory(path).create(recursive: true);

  @override
  Future<bool> exists(String path) => File(path).exists();

  @override
  Future<String> get homePath async => Directory.current.path;

  @override
  Future<DiskSpaceInfo?> getDiskSpaceInfo(String path) async => null;

  @override
  String normalizePath(String path) => p.normalize(path);

  @override
  String joinPath(String parent, String child) => p.join(parent, child);

  @override
  String basename(String path) => p.basename(path);

  @override
  String dirname(String path) => p.dirname(path);

  @override
  Future<List<FileEntry>> search(
    String path,
    String query, {
    bool recursive = false,
  }) async => const [];

  @override
  bool supports(ProviderCapability capability) => true;
}
