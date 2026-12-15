// Guards AGENTS.md §3A — "Tek Operasyon Motoru".
//
// Every file operation runs through the operation engine
// (`FileOperationsService` + `OperationScheduler`). Code outside the engine
// must not call storage-provider mutations, the archive engine or the chunk
// engine directly. Otherwise a fix in the engine would not reach that path.
//
// Places that break the rule today are listed in [_knownDebt] with an exact
// occurrence count. The list may only shrink: a new call fails the test, and
// so does a call that was removed while its entry stayed in the list.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Files and folders that make up the engine (layer 3 core and layers 4-6).
/// Paths are relative to the repository root, with `/` separators.
const _engineFiles = <String>{
  'lib/features/file_operations/file_operations_service.dart',
  'lib/features/file_operations/archive_service.dart',
  'lib/features/file_operations/archive_compression_engine.dart',
  'lib/features/file_operations/file_chunk_service.dart',
};
const _engineFolders = <String>{
  'lib/core/storage/',
  'lib/features/file_operations/operation_manager/',
};

/// Known violations, by file, then by detected call, with the exact count.
/// Remove an entry once the phase named next to it has moved that call into
/// the engine. Never add one.
const _knownDebt = <String, Map<String, int>>{
  // Empty since Faz 4: every operation runs through the engine.
};

const _providerMutations = 'copy|write|delete|move|rename|mkdir|createFile';

/// Finds engine-only calls in Dart [source] and returns one label per call:
/// `provider.<method>`, `archive.<method>` or `chunk.<method>`.
List<String> findEngineOnlyCalls(String source) {
  final code = _stripComments(source);
  final calls = <String>[];

  // Receivers that are storage providers: by naming convention
  // (`provider`, `destProvider`, ...) or declared as StorageProvider here.
  final declared = RegExp(
    r'\bStorageProvider\??\s+([a-z_]\w*)',
  ).allMatches(code).map((m) => RegExp.escape(m.group(1)!)).toSet();
  final receiver = [r'\w*[Pp]rovider', ...declared].join('|');
  final providerCall = RegExp(
    '\\b(?:$receiver)\\b!?\\s*\\.\\s*($_providerMutations)\\s*\\(',
  );
  for (final m in providerCall.allMatches(code)) {
    calls.add('provider.${m.group(1)}');
  }

  // Archive engine: these method names belong to it whatever the receiver.
  final archiveOnly = RegExp(
    r'\.\s*(compressManifest|copyArchiveTo|cancelCurrentOperation)\s*\(',
  );
  for (final m in archiveOnly.allMatches(code)) {
    calls.add('archive.${m.group(1)}');
  }
  // Generic names count only on an archive receiver.
  final archiveGeneric = RegExp(
    r'\b\w*[Aa]rchive\w*\b\s*\.\s*(compress|extract)\s*\(',
  );
  for (final m in archiveGeneric.allMatches(code)) {
    calls.add('archive.${m.group(1)}');
  }

  // Chunk engine: `FileChunkService().split(` or a `*chunk*` receiver.
  final chunkCall = RegExp(
    r'(?:FileChunkService\s*\(\s*\)|\b\w*[Cc]hunk\w*\b)\s*\.\s*(split|merge)\s*\(',
  );
  for (final m in chunkCall.allMatches(code)) {
    calls.add('chunk.${m.group(1)}');
  }
  return calls;
}

/// Removes `/* */` blocks and whole-line `//` comments, so prose that names a
/// call is not counted. Line count is kept stable.
String _stripComments(String source) {
  final withoutBlocks = source.replaceAllMapped(
    RegExp(r'/\*[\s\S]*?\*/'),
    (m) => '\n' * '\n'.allMatches(m.group(0)!).length,
  );
  return withoutBlocks
      .split('\n')
      .map((line) => line.trimLeft().startsWith('//') ? '' : line)
      .join('\n');
}

bool _isEngine(String relativePath) =>
    _engineFiles.contains(relativePath) ||
    _engineFolders.any(relativePath.startsWith);

Map<String, int> _countBy(Iterable<String> labels) {
  final counts = <String, int>{};
  for (final label in labels) {
    counts[label] = (counts[label] ?? 0) + 1;
  }
  return counts;
}

void main() {
  group('detector', () {
    // The guard is only as good as its detector: prove it sees each shape.
    test('finds provider mutations by name and by declared type', () {
      const source = '''
        void f(StorageProvider target) async {
          await destProvider.delete(path);
          sourceProvider
              .copy(a, b, c);
          await provider!.mkdir(path);
          await target.write(path, data);
          await provider.list(path); // reads are allowed
        }
      ''';
      expect(findEngineOnlyCalls(source), [
        'provider.delete',
        'provider.copy',
        'provider.mkdir',
        'provider.write',
      ]);
    });

    test('finds archive and chunk engine calls', () {
      const source = '''
        archiveService.extract(archivePath: x);
        ref.read(archiveServiceProvider.notifier)
            .cancelCurrentOperation();
        await const FileChunkService().merge(parts: p);
        archiveService.isArchive(path); // read-only, allowed
      ''';
      expect(findEngineOnlyCalls(source), [
        'archive.cancelCurrentOperation',
        'archive.extract',
        'chunk.merge',
      ]);
    });

    test('ignores calls named only in comments and unrelated receivers', () {
      const source = '''
        // destProvider.delete(path) would bypass the engine
        /* provider.copy(a, b, c) */
        await service.copy(entries: e);
        await repository.delete(id);
        final s = text.split(',');
      ''';
      expect(findEngineOnlyCalls(source), isEmpty);
    });
  });

  test('only the operation engine mutates storage (AGENTS.md §3A)', () {
    final root = Directory.current.absolute.path;
    final libDir = Directory(p.join(root, 'lib'));
    final found = <String, Map<String, int>>{};

    for (final file in libDir.listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') || file.path.endsWith('.g.dart')) {
        continue;
      }
      final relative = p.posix.joinAll(
        p.split(p.relative(file.path, from: root)),
      );
      if (_isEngine(relative)) continue;
      final calls = findEngineOnlyCalls(file.readAsStringSync());
      if (calls.isNotEmpty) found[relative] = _countBy(calls);
    }

    final problems = <String>[];
    for (final entry in found.entries) {
      final allowed = _knownDebt[entry.key] ?? const <String, int>{};
      for (final call in entry.value.entries) {
        final limit = allowed[call.key] ?? 0;
        if (call.value > limit) {
          problems.add(
            'YENİ İHLAL ${entry.key}: ${call.key} '
            '(${call.value} çağrı, izin verilen $limit). '
            'Bu işi FileOperationsService üzerinden çalıştırın.',
          );
        }
      }
    }
    for (final debt in _knownDebt.entries) {
      for (final call in debt.value.entries) {
        final actual = found[debt.key]?[call.key] ?? 0;
        if (actual < call.value) {
          problems.add(
            'BORÇ AZALDI ${debt.key}: ${call.key} artık $actual çağrı '
            '(listede ${call.value}). _knownDebt listesini güncelleyin.',
          );
        }
      }
    }

    expect(problems, isEmpty, reason: problems.join('\n'));
  });

  // Inside the engine each sub-step has one implementation, so a second
  // private copy of it (as sync once had) cannot come back unnoticed.
  group('one implementation per engine sub-step', () {
    final service = File(
      'lib/features/file_operations/file_operations_service.dart',
    ).readAsStringSync();

    /// Body of the method declared by [signature], up to its closing brace
    /// at member indentation.
    String bodyOf(String signature) {
      final start = service.indexOf(signature);
      expect(start, isNonNegative, reason: '$signature not found');
      final end = service.indexOf('\n  }\n', start);
      return service.substring(start, end);
    }

    test('leaf transfer: provider.copy is called only in _transferLeaf', () {
      final copies = findEngineOnlyCalls(
        service,
      ).where((call) => call == 'provider.copy').length;
      final inLeaf = findEngineOnlyCalls(
        bodyOf('Stream<TransferProgress> _transferLeaf('),
      ).where((call) => call == 'provider.copy').length;
      expect(copies, 1, reason: 'Use _transferLeaf instead of provider.copy');
      expect(inLeaf, 1);
    });

    test('move: sources are deleted only by _deleteMovedSources', () {
      // One declaration plus single-panel (_moveNow) and multi-panel
      // (transferToPanels) moves.
      expect(RegExp(r'\b_deleteMovedSources\(').allMatches(service).length, 3);
      expect(
        bodyOf('Future<TransferProgress> _moveNow('),
        contains('_deleteMovedSources('),
      );
      expect(
        bodyOf('Future<MultiPanelTransferResult> transferToPanels('),
        contains('_deleteMovedSources('),
      );
    });

    test('multi-panel coordinator runs only inside the engine', () {
      final users = <String>[];
      for (final file in Directory('lib').listSync(recursive: true)) {
        if (file is! File || !file.path.endsWith('.dart')) continue;
        if (file.path.endsWith('multi_panel_transfer_coordinator.dart')) {
          continue;
        }
        if (file.readAsStringSync().contains(
          'MultiPanelTransferCoordinator()',
        )) {
          users.add(file.path.replaceAll(r'\', '/'));
        }
      }
      expect(users, [
        'lib/features/file_operations/file_operations_service.dart',
      ]);
    });

    test('stall timeout: one watchdog, used only by _transferLeaf', () {
      // One declaration plus one call; copy, move and sync all get it
      // through the shared leaf transfer.
      expect(RegExp(r'\b_stallGuarded\(').allMatches(service).length, 2);
      expect(
        bodyOf('Stream<TransferProgress> _transferLeaf('),
        contains('_stallGuarded('),
      );
    });

    test('target transaction: backup and restore only via its helpers', () {
      int callsOf(String name) =>
          RegExp('\\b$name\\(').allMatches(service).length;
      // One declaration plus one call from the transaction helpers.
      expect(callsOf('_backupExistingTarget'), 2);
      expect(
        bodyOf('Future<_TargetTransaction> _beginTargetTransaction('),
        contains('_backupExistingTarget('),
      );
      expect(callsOf('_restoreBackup'), 2);
      expect(
        bodyOf('Future<void> _rollbackTargetTransaction('),
        contains('_restoreBackup('),
      );
    });
  });
}
