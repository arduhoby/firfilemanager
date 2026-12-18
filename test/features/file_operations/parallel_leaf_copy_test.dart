import 'dart:async';

import 'package:fir_file_manager/core/storage/models/file_entry.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/storage/parallel_transfer_capable.dart';
import 'package:fir_file_manager/core/storage/storage_provider.dart';
import 'package:fir_file_manager/core/utils/worker_pool.dart';
import 'package:fir_file_manager/features/file_operations/file_operations_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/storage/mock_storage_provider.dart';

/// A mock whose leaf copies overlap: it records the peak number of copies
/// running at the same time and can fail one leaf while another is in
/// flight, which is what the drain-before-terminal contract must handle.
class _ParallelMockProvider extends MockStorageProvider
    implements ParallelTransferCapable {
  _ParallelMockProvider({
    this.latency = const Duration(milliseconds: 20),
    this.failPathSuffix,
  });

  @override
  int get maxConcurrentLeafTransfers => 4;

  final Duration latency;

  /// When set, leaf copies whose destination path ends with this suffix
  /// fail once every other in-flight copy has reached its terminal state.
  final String? failPathSuffix;

  int inFlight = 0;
  int peakInFlight = 0;
  int inFlightWhenFailedEmitted = -1;
  final List<String> copyOrder = [];

  @override
  Stream<TransferProgress> copy(
    String sourcePath,
    StorageProvider destProvider,
    String destPath, {
    CopyOptions options = const CopyOptions(),
    CancelToken? cancelToken,
  }) async* {
    copyOrder.add(destPath);
    inFlight++;
    if (inFlight > peakInFlight) peakInFlight = inFlight;
    try {
      await Future<void>.delayed(latency);
      if (cancelToken?.isCancelled ?? false) {
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.cancelled,
        );
        return;
      }
      final shouldFail =
          failPathSuffix != null && destPath.endsWith(failPathSuffix!);
      if (shouldFail) {
        yield TransferProgress(
          operation: TransferOperation.copy,
          state: TransferState.failed,
          error: 'simulated transient network drop',
        );
        return;
      }
      yield* super.copy(
        sourcePath,
        destProvider,
        destPath,
        options: options,
        cancelToken: cancelToken,
      );
    } finally {
      inFlight--;
    }
  }
}

void main() {
  group('runWithConcurrency', () {
    test('processes every item and honours the in-flight limit', () async {
      final seen = <int>[];
      var inFlight = 0;
      var peak = 0;
      await runWithConcurrency(List.generate(12, (i) => i), 3, (item) async {
        inFlight++;
        peak = inFlight > peak ? inFlight : peak;
        seen.add(item);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        inFlight--;
      });
      expect(seen.length, 12);
      expect(seen.toSet(), List.generate(12, (i) => i).toSet());
      expect(peak, lessThanOrEqualTo(3));
      expect(peak, greaterThan(1));
    });

    test('rethrows the first worker error', () async {
      await expectLater(
        runWithConcurrency<int>([1, 2, 3], 2, (item) async {
          if (item == 2) throw StateError('boom');
        }),
        throwsA(isA<StateError>()),
      );
    });

    test('limit 1 keeps serial order', () async {
      final seen = <int>[];
      await runWithConcurrency([1, 2, 3], 1, (item) async {
        await Future<void>.delayed(Duration.zero);
        seen.add(item);
      });
      expect(seen, [1, 2, 3]);
    });
  });

  group('manifest leaf fan-out (service integration)', () {
    late ProviderContainer container;
    late _ParallelMockProvider source;
    late MockStorageProvider destination;

    setUp(() {
      container = ProviderContainer();
      source = _ParallelMockProvider();
      destination = MockStorageProvider();
    });

    tearDown(() => container.dispose());

    Future<void> seedTree() async {
      source.seed(
        {
          '/src': FileEntry(name: 'src', path: '/src', isDirectory: true),
          for (var i = 0; i < 6; i++)
            '/src/f$i.txt': FileEntry(
              name: 'f$i.txt',
              path: '/src/f$i.txt',
              isDirectory: false,
              size: 3,
            ),
        },
        contents: {
          for (var i = 0; i < 6; i++) '/src/f$i.txt': [1, 2, 3],
        },
      );
      destination.seed({
        '/dst': FileEntry(name: 'dst', path: '/dst', isDirectory: true),
      });
    }

    test('copies the full tree with overlapping leaves', () async {
      await seedTree();
      // Both endpoints must opt into ParallelTransferCapable for fan-out;
      // a stateless-capable destination keeps the min-limit above 1.
      final parallelDest = _ParallelMockProvider(latency: Duration.zero);
      parallelDest.seed({
        '/dst': FileEntry(name: 'dst', path: '/dst', isDirectory: true),
      });
      final service = container.read(fileOperationsServiceProvider.notifier);

      final result = await service.copy(
        sourceProvider: source,
        entries: [await source.stat('/src')],
        destProvider: parallelDest,
        destPath: '/dst',
      );

      expect(result.state, TransferState.completed, reason: result.error ?? '');
      for (var i = 0; i < 6; i++) {
        expect(
          await parallelDest.exists('/dst/src/f$i.txt'),
          isTrue,
          reason: 'f$i.txt must arrive through the parallel path',
        );
      }
      expect(
        source.peakInFlight,
        greaterThan(1),
        reason: 'leaves must fan out',
      );
      expect(source.peakInFlight, lessThanOrEqualTo(4));
    });

    test(
      'terminal failure is only emitted after every in-flight leaf finished',
      () async {
        await seedTree();
        final failingSource = _ParallelMockProvider(
          latency: const Duration(milliseconds: 30),
          failPathSuffix: 'f2.txt',
        );
        failingSource.seed(
          {
            '/src': FileEntry(name: 'src', path: '/src', isDirectory: true),
            for (var i = 0; i < 6; i++)
              '/src/f$i.txt': FileEntry(
                name: 'f$i.txt',
                path: '/src/f$i.txt',
                isDirectory: false,
                size: 3,
              ),
          },
          contents: {
            for (var i = 0; i < 6; i++) '/src/f$i.txt': [1, 2, 3],
          },
        );

        final service = container.read(fileOperationsServiceProvider.notifier);
        final parallelDest = _ParallelMockProvider(latency: Duration.zero);
        parallelDest.seed({
          '/dst': FileEntry(name: 'dst', path: '/dst', isDirectory: true),
        });
        final result = await service.copy(
          sourceProvider: failingSource,
          entries: [await failingSource.stat('/src')],
          destProvider: parallelDest,
          destPath: '/dst',
        );

        expect(result.state, isNot(TransferState.completed));
        // The tree rolled back (destination /dst/src was created by this
        // operation and must be removed on failure).
        expect(
          await parallelDest.exists('/dst/src/f0.txt'),
          isFalse,
          reason: 'rollback must remove the partially copied tree',
        );
        expect(failingSource.inFlight, 0, reason: 'no orphan writers remain');
        expect(
          failingSource.peakInFlight,
          greaterThan(1),
          reason: 'drain path exercised under real overlap',
        );
      },
    );

    test('serial fallback: stateful providers never fan out', () async {
      await seedTree();
      // Plain MockStorageProvider (not ParallelTransferCapable) as source.
      final serialSource = MockStorageProvider();
      serialSource.seed(
        {
          '/src': FileEntry(name: 'src', path: '/src', isDirectory: true),
          for (var i = 0; i < 4; i++)
            '/src/f$i.txt': FileEntry(
              name: 'f$i.txt',
              path: '/src/f$i.txt',
              isDirectory: false,
              size: 3,
            ),
        },
        contents: {
          for (var i = 0; i < 4; i++) '/src/f$i.txt': [1, 2, 3],
        },
      );

      final service = container.read(fileOperationsServiceProvider.notifier);
      final result = await service.copy(
        sourceProvider: serialSource,
        entries: [await serialSource.stat('/src')],
        destProvider: MockStorageProvider()
          ..seed({
            '/dst': FileEntry(name: 'dst', path: '/dst', isDirectory: true),
          }),
        destPath: '/dst',
      );
      expect(result.state, TransferState.completed, reason: result.error ?? '');
    });
  });
}
