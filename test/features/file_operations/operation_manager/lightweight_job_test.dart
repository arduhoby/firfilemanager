// Faz 5: rename, mkdir and createFile run as scheduler jobs, but they are
// metadata-only. They must not wait for a free slot behind long transfers
// (that would look like "new folder hangs"). A lightweight job therefore
// does not count against maxConcurrentJobs and may start out of FIFO order,
// but only when no running job and no earlier queued job claims a
// conflicting resource; ordering between conflicting operations is kept.
import 'dart:async';

import 'package:fir_file_manager/features/file_operations/operation_manager/operation_job.dart';
import 'package:fir_file_manager/features/file_operations/operation_manager/operation_resource.dart';
import 'package:fir_file_manager/features/file_operations/operation_manager/operation_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ResourceClaim write(String path) => ResourceClaim(
    resource: OperationResourceKey(
      providerId: 'local',
      path: path,
      caseSensitive: true,
    ),
    access: ResourceAccess.write,
    scope: ResourceScope.subtree,
  );

  late OperationScheduler scheduler;
  final gates = <String, Completer<void>>{};
  final started = <String>[];

  setUp(() {
    scheduler = OperationScheduler(maxConcurrentJobs: 2);
    gates.clear();
    started.clear();
  });
  tearDown(() async {
    for (final gate in gates.values) {
      if (!gate.isCompleted) gate.complete();
    }
    await scheduler.close();
  });

  OperationJobHandle submit(
    String id,
    String path, {
    bool lightweight = false,
    bool hold = false,
  }) {
    final gate = gates[id] = Completer<void>();
    if (!hold) gate.complete();
    return scheduler.submit(
      OperationJob(
        id: id,
        type: lightweight ? OperationType.rename : OperationType.copy,
        label: id,
        claims: [write(path)],
        lightweight: lightweight,
        run: (_) async {
          started.add(id);
          await gate.future;
        },
      ),
    );
  }

  OperationJobState stateOf(String id) =>
      scheduler.snapshot.singleWhere((job) => job.id == id).state;

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('starts while every slot is taken by long jobs', () async {
    submit('copy1', '/a', hold: true);
    submit('copy2', '/b', hold: true);
    submit('copy3', '/c', hold: true);
    final mkdir = submit('mkdir', '/d', lightweight: true);
    await settle();

    expect(stateOf('copy3'), OperationJobState.queued);
    expect((await mkdir.completion).state, OperationJobState.completed);
    expect(started, ['copy1', 'copy2', 'mkdir']);
  });

  test('waits for a running job that holds the same resource', () async {
    submit('copy', '/a', hold: true);
    final rename = submit('rename', '/a/x', lightweight: true);
    await settle();

    final snapshot = scheduler.snapshot.singleWhere((j) => j.id == 'rename');
    expect(snapshot.state, OperationJobState.waitingForResources);
    expect(snapshot.waitingForJobId, 'copy');
    gates['copy']!.complete();
    expect((await rename.completion).state, OperationJobState.completed);
    expect(started, ['copy', 'rename']);
  });

  test(
    'does not overtake an earlier queued job on the same resource',
    () async {
      submit('copy1', '/a', hold: true);
      submit('copy2', '/b', hold: true);
      submit('copy3', '/c', hold: true); // queued: no free slot
      final rename = submit('rename', '/c/x', lightweight: true);
      await settle();

      final snapshot = scheduler.snapshot.singleWhere((j) => j.id == 'rename');
      expect(snapshot.state, OperationJobState.waitingForResources);
      expect(snapshot.waitingForJobId, 'copy3');
      gates['copy1']!.complete();
      await settle();
      expect(started, ['copy1', 'copy2', 'copy3']);
      gates['copy3']!.complete();
      await rename.completion;
      expect(started.last, 'rename');
    },
  );

  test('a later long job does not overtake a waiting lightweight job on the '
      'same resource', () async {
    submit('copy1', '/a', hold: true);
    submit('rename', '/a/x', lightweight: true); // waits for copy1
    submit('copy2', '/a/x/y', hold: true); // must wait for rename
    await settle();

    expect(stateOf('copy2'), isNot(OperationJobState.running));
    gates['copy1']!.complete();
    await settle();
    await settle();
    expect(started, ['copy1', 'rename', 'copy2']);
  });
}
