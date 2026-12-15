import 'dart:async';

import 'package:fir_file_manager/features/file_operations/operation_manager/operation_job.dart';
import 'package:fir_file_manager/features/file_operations/operations_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows queued and waiting operations in scheduler order', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: OperationsList(
          operations: [
            OperationJobSnapshot(
              id: 'copy-1',
              type: OperationType.copy,
              label: 'Belgeleri kopyala',
              state: OperationJobState.running,
              source: '/kaynak',
              target: '/hedef',
              transferredBytes: 512,
              totalBytes: 1024,
            ),
            OperationJobSnapshot(
              id: 'move-2',
              type: OperationType.move,
              label: 'Fotoğrafları taşı',
              state: OperationJobState.waitingForResources,
              waitingForJobId: 'copy-1',
            ),
          ],
        ),
      ),
    );

    expect(find.text('Çalışıyor'), findsOneWidget);
    expect(find.text('Kaynak bekliyor'), findsOneWidget);
    expect(find.text('Kaynak: /kaynak'), findsOneWidget);
    expect(find.text('Hedef: /hedef'), findsOneWidget);
    expect(find.text('512 B / 1 KB'), findsOneWidget);
    expect(find.text('Bekleme nedeni: copy-1'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('operation-copy-1'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('operation-move-2'))).dy,
      ),
    );
  });

  testWidgets('shows completed, cancelled, and failed states separately', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: OperationsList(
          operations: [
            OperationJobSnapshot(
              id: 'done',
              type: OperationType.copy,
              label: 'Tamamlandı',
              state: OperationJobState.completed,
            ),
            OperationJobSnapshot(
              id: 'cancelled',
              type: OperationType.move,
              label: 'İptal edildi',
              state: OperationJobState.cancelled,
            ),
            OperationJobSnapshot(
              id: 'failed',
              type: OperationType.delete,
              label: 'Hata',
              state: OperationJobState.failed,
              error: 'Erişim reddedildi',
            ),
          ],
        ),
      ),
    );

    expect(find.text('Tamamlandı'), findsNWidgets(2));
    expect(find.text('İptal edildi'), findsNWidgets(2));
    expect(find.text('Hata'), findsNWidgets(2));
    expect(find.text('Hata: Erişim reddedildi'), findsOneWidget);
  });

  testWidgets('cancels queued, waiting, and running operations only', (
    tester,
  ) async {
    final cancelled = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: OperationsList(
          onCancel: (operationId) {
            cancelled.add(operationId);
            return true;
          },
          operations: const [
            OperationJobSnapshot(
              id: 'queued',
              type: OperationType.copy,
              label: 'Sıradaki',
              state: OperationJobState.queued,
            ),
            OperationJobSnapshot(
              id: 'waiting',
              type: OperationType.move,
              label: 'Bekleyen',
              state: OperationJobState.waitingForResources,
            ),
            OperationJobSnapshot(
              id: 'running',
              type: OperationType.copy,
              label: 'Çalışan',
              state: OperationJobState.running,
            ),
            OperationJobSnapshot(
              id: 'completed',
              type: OperationType.copy,
              label: 'Biten',
              state: OperationJobState.completed,
            ),
            OperationJobSnapshot(
              id: 'cancelling',
              type: OperationType.copy,
              label: 'İptal edilen',
              state: OperationJobState.cancelling,
            ),
          ],
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('cancel-operation-queued')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('cancel-operation-waiting')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('cancel-operation-running')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('cancel-operation-completed')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('cancel-operation-cancelling')),
      findsNothing,
    );
    expect(find.bySemanticsLabel('İptal'), findsNWidgets(3));

    await tester.tap(find.byKey(const ValueKey('cancel-operation-waiting')));
    expect(cancelled, ['waiting']);
  });

  testWidgets(
    'reopening operations UI preserves live scheduler state and stream',
    (tester) async {
      final streamController =
          StreamController<List<OperationJobSnapshot>>.broadcast();
      addTearDown(streamController.close);

      final initialSnapshots = [
        const OperationJobSnapshot(
          id: 'job-1',
          type: OperationType.copy,
          label: 'Kopya',
          state: OperationJobState.running,
          source: '/a',
          target: '/b',
          transferredBytes: 100,
          totalBytes: 500,
        ),
        const OperationJobSnapshot(
          id: 'job-2',
          type: OperationType.move,
          label: 'Taşıma',
          state: OperationJobState.waitingForResources,
          waitingForJobId: 'job-1',
        ),
      ];

      // 1. Open the UI
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StreamBuilder<List<OperationJobSnapshot>>(
              stream: streamController.stream,
              initialData: initialSnapshots,
              builder: (context, snapshot) =>
                  OperationsList(operations: snapshot.data ?? const []),
            ),
          ),
        ),
      );

      expect(find.text('Kopya'), findsOneWidget);
      expect(find.text('Taşıma'), findsOneWidget);
      expect(find.text('100 B / 500 B'), findsOneWidget);
      expect(find.text('Bekleme nedeni: job-1'), findsOneWidget);

      // 2. Close the UI (unmount)
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      expect(find.text('Kopya'), findsNothing);

      // 3. Reopen the UI with updated progress from the same live scheduler stream
      final updatedSnapshots = [
        const OperationJobSnapshot(
          id: 'job-1',
          type: OperationType.copy,
          label: 'Kopya',
          state: OperationJobState.running,
          source: '/a',
          target: '/b',
          transferredBytes: 300,
          totalBytes: 500,
        ),
        const OperationJobSnapshot(
          id: 'job-2',
          type: OperationType.move,
          label: 'Taşıma',
          state: OperationJobState.waitingForResources,
          waitingForJobId: 'job-1',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StreamBuilder<List<OperationJobSnapshot>>(
              stream: streamController.stream,
              initialData: updatedSnapshots,
              builder: (context, snapshot) =>
                  OperationsList(operations: snapshot.data ?? const []),
            ),
          ),
        ),
      );

      expect(find.text('Kopya'), findsOneWidget);
      expect(find.text('300 B / 500 B'), findsOneWidget);
      expect(find.text('Bekleme nedeni: job-1'), findsOneWidget);
    },
  );
}
