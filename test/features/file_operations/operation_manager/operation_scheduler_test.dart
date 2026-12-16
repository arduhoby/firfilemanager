import 'dart:async';

import 'package:fir_file_manager/features/file_operations/operation_manager/operation_job.dart';
import 'package:fir_file_manager/features/file_operations/operation_manager/operation_resource.dart';
import 'package:fir_file_manager/features/file_operations/operation_manager/operation_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  OperationResourceKey key(String path) => OperationResourceKey(
    providerId: 'webdav-home',
    path: path,
    caseSensitive: false,
  );

  OperationJob job(
    String id,
    List<ResourceClaim> claims,
    Future<void> Function(OperationExecutionContext context) run,
  ) => OperationJob(
    id: id,
    type: OperationType.copy,
    label: id,
    claims: claims,
    run: run,
  );

  test(
    'competing writes are FIFO queued until the first write releases',
    () async {
      final scheduler = OperationScheduler(maxConcurrentJobs: 2);
      addTearDown(scheduler.close);
      final gate = Completer<void>();
      final started = <String>[];
      final first = scheduler.submit(
        job(
          'first',
          [
            ResourceClaim(
              resource: key('/target/a'),
              access: ResourceAccess.write,
            ),
          ],
          (_) async {
            started.add('first');
            await gate.future;
          },
        ),
      );
      final second = scheduler.submit(
        job('second', [
          ResourceClaim(
            resource: key('/target/a'),
            access: ResourceAccess.write,
          ),
        ], (_) async => started.add('second')),
      );

      await Future<void>.delayed(Duration.zero);
      expect(started, ['first']);
      expect(
        scheduler.snapshot.singleWhere((state) => state.id == 'second').state,
        OperationJobState.waitingForResources,
      );
      gate.complete();
      expect((await first.completion).state, OperationJobState.completed);
      expect((await second.completion).state, OperationJobState.completed);
      expect(started, ['first', 'second']);
    },
  );

  test('shared reads run concurrently on the same resource', () async {
    final scheduler = OperationScheduler(maxConcurrentJobs: 2);
    addTearDown(scheduler.close);
    final gate = Completer<void>();
    final started = <String>[];
    final one = scheduler.submit(
      job(
        'read-1',
        [
          ResourceClaim(
            resource: key('/source/file'),
            access: ResourceAccess.read,
          ),
        ],
        (_) async {
          started.add('one');
          await gate.future;
        },
      ),
    );
    final two = scheduler.submit(
      job(
        'read-2',
        [
          ResourceClaim(
            resource: key('/source/file'),
            access: ResourceAccess.read,
          ),
        ],
        (_) async {
          started.add('two');
          await gate.future;
        },
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(started, containsAll(['one', 'two']));
    gate.complete();
    await Future.wait([one.completion, two.completion]);
  });

  test('subtree write conflicts with a descendant read', () async {
    final scheduler = OperationScheduler(maxConcurrentJobs: 2);
    addTearDown(scheduler.close);
    final gate = Completer<void>();
    final first = scheduler.submit(
      job('move-folder', [
        ResourceClaim(
          resource: key('/photos'),
          access: ResourceAccess.write,
          scope: ResourceScope.subtree,
        ),
      ], (_) => gate.future),
    );
    final second = scheduler.submit(
      job('copy-child', [
        ResourceClaim(
          resource: key('/photos/2026/a.jpg'),
          access: ResourceAccess.read,
        ),
      ], (_) async {}),
    );
    await Future<void>.delayed(Duration.zero);
    final waiting = scheduler.snapshot.singleWhere(
      (state) => state.id == 'copy-child',
    );
    expect(waiting.state, OperationJobState.waitingForResources);
    expect(waiting.waitingForJobId, 'move-folder');
    gate.complete();
    await Future.wait([first.completion, second.completion]);
  });

  test(
    'cancelling a running job releases locks when its runner observes token',
    () async {
      final scheduler = OperationScheduler(maxConcurrentJobs: 1);
      addTearDown(scheduler.close);
      final observedCancellation = Completer<void>();
      final first = scheduler.submit(
        job(
          'first',
          [
            ResourceClaim(
              resource: key('/target'),
              access: ResourceAccess.write,
            ),
          ],
          (context) async {
            while (!context.isCancelled) {
              await Future<void>.delayed(const Duration(milliseconds: 1));
            }
            observedCancellation.complete();
            context.throwIfCancelled();
          },
        ),
      );
      final second = scheduler.submit(
        job('second', [
          ResourceClaim(resource: key('/target'), access: ResourceAccess.write),
        ], (_) async {}),
      );
      await Future<void>.delayed(Duration.zero);
      expect(scheduler.cancel('first'), isTrue);
      await observedCancellation.future;
      expect((await first.completion).state, OperationJobState.cancelled);
      expect((await second.completion).state, OperationJobState.completed);
    },
  );

  test(
    'cancelling a queued job prevents only that job from starting',
    () async {
      final scheduler = OperationScheduler(maxConcurrentJobs: 1);
      addTearDown(scheduler.close);
      final gate = Completer<void>();
      final started = <String>[];
      final first = scheduler.submit(
        job(
          'first',
          [
            ResourceClaim(
              resource: key('/target'),
              access: ResourceAccess.write,
            ),
          ],
          (_) async {
            started.add('first');
            await gate.future;
          },
        ),
      );
      final cancelled = scheduler.submit(
        job('cancelled', [
          ResourceClaim(resource: key('/target'), access: ResourceAccess.write),
        ], (_) async => started.add('cancelled')),
      );
      final unaffected = scheduler.submit(
        job('unaffected', [
          ResourceClaim(resource: key('/target'), access: ResourceAccess.write),
        ], (_) async => started.add('unaffected')),
      );

      await Future<void>.delayed(Duration.zero);
      expect(
        scheduler.snapshot
            .singleWhere((state) => state.id == 'cancelled')
            .state,
        OperationJobState.queued,
      );
      expect(scheduler.cancel('cancelled'), isTrue);
      expect(
        scheduler.snapshot
            .singleWhere((state) => state.id == 'cancelled')
            .state,
        OperationJobState.cancelled,
      );
      gate.complete();

      expect((await first.completion).state, OperationJobState.completed);
      expect((await cancelled.completion).state, OperationJobState.cancelled);
      expect((await unaffected.completion).state, OperationJobState.completed);
      expect(started, ['first', 'unaffected']);
    },
  );

  test('cancelling a waiting job prevents it from starting', () async {
    final scheduler = OperationScheduler(maxConcurrentJobs: 2);
    addTearDown(scheduler.close);
    final gate = Completer<void>();
    final started = <String>[];
    final first = scheduler.submit(
      job(
        'first',
        [ResourceClaim(resource: key('/target'), access: ResourceAccess.write)],
        (_) async {
          started.add('first');
          await gate.future;
        },
      ),
    );
    final waiting = scheduler.submit(
      job('waiting', [
        ResourceClaim(resource: key('/target'), access: ResourceAccess.write),
      ], (_) async => started.add('waiting')),
    );
    final unaffected = scheduler.submit(
      job('unaffected', [
        ResourceClaim(resource: key('/target'), access: ResourceAccess.write),
      ], (_) async => started.add('unaffected')),
    );

    expect(
      scheduler.snapshot.singleWhere((state) => state.id == 'waiting').state,
      OperationJobState.waitingForResources,
    );
    expect(scheduler.cancel('waiting'), isTrue);
    expect((await waiting.completion).state, OperationJobState.cancelled);

    gate.complete();
    expect((await first.completion).state, OperationJobState.completed);
    expect((await unaffected.completion).state, OperationJobState.completed);
    expect(started, ['first', 'unaffected']);
  });

  test('terminal jobs keep their id and reject further cancellation', () async {
    final scheduler = OperationScheduler();
    addTearDown(scheduler.close);
    final handle = scheduler.submit(job('complete', const [], (_) async {}));

    final result = await handle.completion;

    expect(result.id, 'complete');
    expect(result.state, OperationJobState.completed);
    expect(scheduler.cancel('complete'), isFalse);
    expect(
      () => scheduler.submit(job('complete', const [], (_) async {})),
      throwsStateError,
    );
  });

  test('snapshots expose immutable metadata and reported progress', () async {
    final scheduler = OperationScheduler();
    addTearDown(scheduler.close);
    final gate = Completer<void>();
    final states = <OperationJobSnapshot>[];
    final subscription = scheduler.states.listen((snapshot) {
      states.add(snapshot.single);
    });
    addTearDown(subscription.cancel);

    final handle = scheduler.submit(
      OperationJob(
        id: 'copy-reporting',
        type: OperationType.copy,
        label: 'Kopyalama',
        source: '/source/report.pdf',
        target: '/target/report.pdf',
        sourceProviderId: 'local',
        targetProviderId: 'onedrive-1',
        claims: const [],
        run: (context) async {
          context.reportProgress(transferredBytes: 25, totalBytes: 100);
          await gate.future;
        },
      ),
    );

    await Future<void>.delayed(Duration.zero);
    final current = scheduler.snapshot.single;
    expect(current.id, 'copy-reporting');
    expect(current.type, OperationType.copy);
    expect(current.source, '/source/report.pdf');
    expect(current.target, '/target/report.pdf');
    expect(current.sourceProviderId, 'local');
    expect(current.targetProviderId, 'onedrive-1');
    expect(current.state, OperationJobState.running);
    expect(current.transferredBytes, 25);
    expect(current.totalBytes, 100);
    expect(current.progress, .25);
    expect(states.first.state, OperationJobState.queued);
    expect(states.first.transferredBytes, 0);
    expect(states.first.totalBytes, isNull);

    gate.complete();
    expect((await handle.completion).state, OperationJobState.completed);
    expect(
      states.map((state) => state.state),
      contains(OperationJobState.completed),
    );
  });

  test(
    'failed snapshots keep the error summary distinct from cancellation',
    () async {
      final scheduler = OperationScheduler();
      addTearDown(scheduler.close);

      final failed = scheduler.submit(
        job('failed', const [], (_) async => throw StateError('broken')),
      );

      final result = await failed.completion;
      expect(result.state, OperationJobState.failed);
      expect(result.errorSummary, 'Bad state: broken');
      expect(result.error, result.errorSummary);
    },
  );

  test(
    'atomic sorted claims avoid deadlock and preserve FIFO fairness',
    () async {
      final scheduler = OperationScheduler(maxConcurrentJobs: 2);
      addTearDown(scheduler.close);
      final gate = Completer<void>();
      final order = <String>[];
      final first = scheduler.submit(
        job(
          'first',
          [
            ResourceClaim(resource: key('/b'), access: ResourceAccess.write),
            ResourceClaim(resource: key('/a'), access: ResourceAccess.write),
          ],
          (_) async {
            order.add('first');
            await gate.future;
          },
        ),
      );
      final second = scheduler.submit(
        job('second', [
          ResourceClaim(resource: key('/a'), access: ResourceAccess.write),
          ResourceClaim(resource: key('/b'), access: ResourceAccess.write),
        ], (_) async => order.add('second')),
      );
      final third = scheduler.submit(
        job('third', [
          ResourceClaim(
            resource: key('/unrelated'),
            access: ResourceAccess.write,
          ),
        ], (_) async => order.add('third')),
      );
      await Future<void>.delayed(Duration.zero);
      expect(order, ['first']);
      expect(
        scheduler.snapshot.singleWhere((state) => state.id == 'third').state,
        OperationJobState.queued,
      );
      gate.complete();
      await Future.wait([
        first.completion,
        second.completion,
        third.completion,
      ]);
      expect(order, ['first', 'second', 'third']);
    },
  );

  test(
    'normal operations preserve strict FIFO order without conflicts',
    () async {
      final scheduler = OperationScheduler(maxConcurrentJobs: 1);
      addTearDown(scheduler.close);
      final order = <String>[];

      final j1 = scheduler.submit(
        job('j1', const [], (_) async => order.add('j1')),
      );
      final j2 = scheduler.submit(
        job('j2', const [], (_) async => order.add('j2')),
      );
      final j3 = scheduler.submit(
        job('j3', const [], (_) async => order.add('j3')),
      );

      await Future.wait([j1.completion, j2.completion, j3.completion]);
      expect(order, ['j1', 'j2', 'j3']);
    },
  );

  test(
    'waiting operation starts exactly once when blocking resource is released',
    () async {
      final scheduler = OperationScheduler(maxConcurrentJobs: 2);
      addTearDown(scheduler.close);
      final gate = Completer<void>();
      var waitingRuns = 0;

      final blocker = scheduler.submit(
        job('blocker', [
          ResourceClaim(resource: key('/target'), access: ResourceAccess.write),
        ], (_) => gate.future),
      );
      final waiting = scheduler.submit(
        job('waiting', [
          ResourceClaim(resource: key('/target'), access: ResourceAccess.write),
        ], (_) async => waitingRuns++),
      );

      await Future<void>.delayed(Duration.zero);
      expect(
        scheduler.snapshot.singleWhere((s) => s.id == 'waiting').state,
        OperationJobState.waitingForResources,
      );
      expect(waitingRuns, 0);

      gate.complete();
      await Future.wait([blocker.completion, waiting.completion]);
      expect(waitingRuns, 1);
      expect((await waiting.completion).state, OperationJobState.completed);
    },
  );

  test('cancelAll covers active, waiting, and queued operations', () async {
    final scheduler = OperationScheduler(maxConcurrentJobs: 1);
    addTearDown(scheduler.close);
    final started = <String>[];

    final active = scheduler.submit(
      job(
        'active',
        [ResourceClaim(resource: key('/target'), access: ResourceAccess.write)],
        (ctx) async {
          started.add('active');
          while (!ctx.isCancelled) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          throw const OperationCancelledException();
        },
      ),
    );

    final waiting = scheduler.submit(
      job('waiting', [
        ResourceClaim(resource: key('/target'), access: ResourceAccess.write),
      ], (_) async => started.add('waiting')),
    );

    final queued = scheduler.submit(
      job('queued', const [], (_) async => started.add('queued')),
    );

    await Future<void>.delayed(Duration.zero);
    expect(started, ['active']);
    expect(
      scheduler.snapshot.singleWhere((s) => s.id == 'active').state,
      OperationJobState.running,
    );
    expect(
      scheduler.snapshot.singleWhere((s) => s.id == 'waiting').state,
      OperationJobState.queued,
    );

    scheduler.cancelAll();

    expect(
      scheduler.snapshot.singleWhere((s) => s.id == 'active').state,
      OperationJobState.cancelling,
    );
    expect(
      scheduler.snapshot.singleWhere((s) => s.id == 'waiting').state,
      OperationJobState.cancelled,
    );
    expect(
      scheduler.snapshot.singleWhere((s) => s.id == 'queued').state,
      OperationJobState.cancelled,
    );

    final results = await Future.wait([
      active.completion,
      waiting.completion,
      queued.completion,
    ]);

    expect(
      results.every((r) => r.state == OperationJobState.cancelled),
      isTrue,
    );
    expect(started, ['active']); // waiting and queued never started
  });

  test('scheduler state changes emit snapshots in correct sequence', () async {
    final scheduler = OperationScheduler(maxConcurrentJobs: 1);
    addTearDown(scheduler.close);
    final history = <List<OperationJobState>>[];
    final subscription = scheduler.states.listen((snapshots) {
      history.add(snapshots.map((s) => s.state).toList());
    });
    addTearDown(subscription.cancel);

    final gate = Completer<void>();
    final handle = scheduler.submit(
      OperationJob(
        id: 'tracked-job',
        type: OperationType.copy,
        label: 'Tracked',
        source: '/src',
        target: '/dst',
        claims: const [],
        run: (ctx) async {
          ctx.reportProgress(transferredBytes: 50, totalBytes: 100);
          await gate.future;
        },
      ),
    );

    await Future<void>.delayed(Duration.zero);
    gate.complete();
    await handle.completion;

    final jobStates = history.expand((states) => states).toList();
    expect(
      jobStates,
      containsAllInOrder([
        OperationJobState.queued,
        OperationJobState.running,
        OperationJobState.completed,
      ]),
    );
  });

  test(
    'waiting job reason and blocker ID are accurately exposed in snapshot',
    () async {
      final scheduler = OperationScheduler(maxConcurrentJobs: 2);
      addTearDown(scheduler.close);
      final gate = Completer<void>();

      final blocker = scheduler.submit(
        job('blocker-1', [
          ResourceClaim(
            resource: key('/exclusive'),
            access: ResourceAccess.write,
          ),
        ], (_) => gate.future),
      );

      final waiting = scheduler.submit(
        job('waiting-1', [
          ResourceClaim(
            resource: key('/exclusive'),
            access: ResourceAccess.write,
          ),
        ], (_) async {}),
      );

      await Future<void>.delayed(Duration.zero);

      final waitingSnapshot = scheduler.snapshot.singleWhere(
        (s) => s.id == 'waiting-1',
      );
      expect(waitingSnapshot.state, OperationJobState.waitingForResources);
      expect(waitingSnapshot.waitingForJobId, 'blocker-1');
      expect(waitingSnapshot.waitingReason, contains('blocker-1'));

      gate.complete();
      await Future.wait([blocker.completion, waiting.completion]);
    },
  );

  test(
    'completed, cancelled, and failed operations remain strictly distinct in snapshot',
    () async {
      final scheduler = OperationScheduler(maxConcurrentJobs: 3);
      addTearDown(scheduler.close);

      final completedHandle = scheduler.submit(
        job('job-complete', const [], (_) async {}),
      );

      final cancelledHandle = scheduler.submit(
        job('job-cancel', const [], (ctx) async {
          while (!ctx.isCancelled) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          throw const OperationCancelledException();
        }),
      );

      final failedHandle = scheduler.submit(
        job(
          'job-fail',
          const [],
          (_) async => throw StateError('simulated error'),
        ),
      );

      await Future<void>.delayed(Duration.zero);
      scheduler.cancel('job-cancel');

      final results = await Future.wait([
        completedHandle.completion,
        cancelledHandle.completion,
        failedHandle.completion,
      ]);

      expect(results[0].state, OperationJobState.completed);
      expect(results[0].isTerminal, isTrue);
      expect(results[0].error, isNull);

      expect(results[1].state, OperationJobState.cancelled);
      expect(results[1].isTerminal, isTrue);
      expect(results[1].error, isNull);

      expect(results[2].state, OperationJobState.failed);
      expect(results[2].isTerminal, isTrue);
      expect(results[2].error, contains('simulated error'));
      expect(results[2].errorSummary, contains('simulated error'));

      final snap = scheduler.snapshot;
      expect(
        snap.singleWhere((s) => s.id == 'job-complete').state,
        OperationJobState.completed,
      );
      expect(
        snap.singleWhere((s) => s.id == 'job-cancel').state,
        OperationJobState.cancelled,
      );
      expect(
        snap.singleWhere((s) => s.id == 'job-fail').state,
        OperationJobState.failed,
      );
    },
  );

  group('Teslimat 5 — Calisan isi tekil iptal', () {
    test(
      'calisan is running -> cancelling -> cancelled gecisini yapar ve snapshot bunu dogrular',
      () async {
        final scheduler = OperationScheduler(maxConcurrentJobs: 1);
        addTearDown(scheduler.close);

        final stateHistory = <OperationJobState>[];
        final subscription = scheduler.states.listen((snapshots) {
          final j = snapshots.where((s) => s.id == 'job-1').firstOrNull;
          if (j != null) {
            stateHistory.add(j.state);
          }
        });
        addTearDown(subscription.cancel);

        final startedGate = Completer<void>();
        final releaseGate = Completer<void>();

        final handle = scheduler.submit(
          job('job-1', [], (ctx) async {
            startedGate.complete();
            while (!ctx.isCancelled) {
              await Future<void>.delayed(const Duration(milliseconds: 5));
            }
            await releaseGate.future;
            ctx.throwIfCancelled();
          }),
        );

        await startedGate.future;
        expect(
          scheduler.snapshot.firstWhere((s) => s.id == 'job-1').state,
          OperationJobState.running,
        );

        final cancelResult = scheduler.cancel('job-1');
        expect(cancelResult, isTrue);
        expect(
          scheduler.snapshot.firstWhere((s) => s.id == 'job-1').state,
          OperationJobState.cancelling,
        );

        // Tekrarlanan iptal guvenlidir
        expect(scheduler.cancel('job-1'), isTrue);

        releaseGate.complete();
        final finalSnapshot = await handle.completion;

        expect(finalSnapshot.state, OperationJobState.cancelled);
        expect(finalSnapshot.error, isNull);
        expect(finalSnapshot.isTerminal, isTrue);

        // Tamamlanmis/iptal edilmis ise iptal cagirisi yan etki uretmez (false doner)
        expect(scheduler.cancel('job-1'), isFalse);

        expect(
          stateHistory,
          containsAllInOrder([
            OperationJobState.queued,
            OperationJobState.running,
            OperationJobState.cancelling,
            OperationJobState.cancelled,
          ]),
        );
      },
    );

    test(
      'calisan tekil is iptal edildiginde diger aktif ve bekleyen isler etkilenmeden tamamlanir',
      () async {
        final scheduler = OperationScheduler(maxConcurrentJobs: 3);
        addTearDown(scheduler.close);

        final job1Started = Completer<void>();
        final job2Started = Completer<void>();
        final job1Release = Completer<void>();
        final job2Release = Completer<void>();

        // job-1 runs (exclusive on /res1)
        final job1 = scheduler.submit(
          job(
            'job-1',
            [
              ResourceClaim(
                resource: key('/res1'),
                access: ResourceAccess.write,
              ),
            ],
            (ctx) async {
              job1Started.complete();
              while (!ctx.isCancelled) {
                await Future<void>.delayed(const Duration(milliseconds: 5));
              }
              await job1Release.future;
              ctx.throwIfCancelled();
            },
          ),
        );

        // job-2 runs in parallel (exclusive on /res2)
        final job2 = scheduler.submit(
          job(
            'job-2',
            [
              ResourceClaim(
                resource: key('/res2'),
                access: ResourceAccess.write,
              ),
            ],
            (ctx) async {
              job2Started.complete();
              await job2Release.future;
            },
          ),
        );

        // job-3 queued waiting for /res1
        final job3 = scheduler.submit(
          job('job-3', [
            ResourceClaim(resource: key('/res1'), access: ResourceAccess.write),
          ], (ctx) async {}),
        );

        await Future.wait([job1Started.future, job2Started.future]);
        await Future<void>.delayed(Duration.zero);

        // Verify job-3 is waitingForResources
        expect(
          scheduler.snapshot.firstWhere((s) => s.id == 'job-3').state,
          OperationJobState.waitingForResources,
        );

        // Cancel only running job-1
        expect(scheduler.cancel('job-1'), isTrue);
        expect(
          scheduler.snapshot.firstWhere((s) => s.id == 'job-1').state,
          OperationJobState.cancelling,
        );
        expect(
          scheduler.snapshot.firstWhere((s) => s.id == 'job-2').state,
          OperationJobState.running,
        );
        expect(
          scheduler.snapshot.firstWhere((s) => s.id == 'job-3').state,
          OperationJobState.waitingForResources,
        );

        // Release job-1 cancellation and job-2 execution
        job1Release.complete();
        job2Release.complete();

        final res1 = await job1.completion;
        final res2 = await job2.completion;
        final res3 = await job3.completion;

        expect(res1.state, OperationJobState.cancelled);
        expect(res2.state, OperationJobState.completed);
        expect(res3.state, OperationJobState.completed);
      },
    );

    test(
      'iptal sirasinda veya sonrasinda hata firlatilsa bile sonuc genel hata (failed) degil cancelled olur',
      () async {
        final scheduler = OperationScheduler(maxConcurrentJobs: 1);
        addTearDown(scheduler.close);

        final started = Completer<void>();
        final handle = scheduler.submit(
          job('job-throwing-on-cancel', [], (ctx) async {
            started.complete();
            while (!ctx.isCancelled) {
              await Future<void>.delayed(const Duration(milliseconds: 5));
            }
            // Throws generic exception instead of OperationCancelledException
            throw Exception('Network aborted during cancel');
          }),
        );

        await started.future;
        scheduler.cancel('job-throwing-on-cancel');

        final finalSnapshot = await handle.completion;
        expect(finalSnapshot.state, OperationJobState.cancelled);
        expect(finalSnapshot.error, isNull);
      },
    );
  });
}
