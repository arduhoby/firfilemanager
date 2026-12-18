import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:fir_file_manager/core/theme/app_theme.dart';
import 'package:fir_file_manager/features/file_operations/operation_manager/operation_job.dart';
import 'package:fir_file_manager/features/shell_adaptive/widgets/operation_progress_panel.dart';
import 'package:fir_file_manager/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a delete counts items, so empty folders left do not read 100%', () {
    // Every file's bytes are gone; 271 empty folders are still to delete.
    final progress = TransferProgress(
      operation: TransferOperation.delete,
      state: TransferState.inProgress,
      overallBytesTransferred: 384,
      overallTotalBytes: 384,
      filesTransferred: 5980,
      totalFiles: 6251,
    );

    expect(progressRouteValue(progress), closeTo(5980 / 6251, 1e-9));
  });

  const route = OperationRoute(
    source: OperationRouteEnd(
      label: 'Yerel',
      icon: Icons.computer,
      color: Colors.teal,
    ),
    target: OperationRouteEnd(
      label: 'OneDrive',
      icon: Icons.cloud_circle,
      color: Colors.blue,
    ),
  );

  TransferProgress copying({
    TransferPhase? phase,
    String? stage,
    double speed = 1024 * 1024,
    bool isPaused = false,
  }) => TransferProgress(
    operation: TransferOperation.copy,
    state: TransferState.inProgress,
    currentFile: null,
    bytesTransferred: 30 * 1024 * 1024,
    totalBytes: 95 * 1024 * 1024,
    overallBytesTransferred: 30 * 1024 * 1024,
    overallTotalBytes: 95 * 1024 * 1024,
    filesTransferred: 3,
    totalFiles: 12,
    speed: speed,
    phase: phase,
    stage: stage,
    isPaused: isPaused,
  );

  Future<void> show(
    WidgetTester tester,
    TransferProgress progress, {
    OperationRoute? route,
    VoidCallback? onExplain,
    VoidCallback? onDismiss,
  }) async {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        locale: const Locale('tr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: OperationProgressPanel(
              progress: progress,
              route: route,
              onTogglePause: () {},
              onMinimize: () {},
              onCancel: () {},
              onExplain: onExplain,
              onDismiss: onDismiss,
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('the route names both ends and the phase track is shown', (
    tester,
  ) async {
    await show(tester, copying(), route: route);
    expect(find.text('Yerel'), findsOneWidget);
    expect(find.text('OneDrive'), findsOneWidget);
    expect(find.byIcon(Icons.computer), findsOneWidget);
    expect(find.byIcon(Icons.cloud_circle), findsOneWidget);
    for (final label in ['Hazırlık', 'Aktarım', 'Tamamlama', 'Doğrulama']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('%32'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('while the server finishes the time is unknown, not invented', (
    tester,
  ) async {
    await show(
      tester,
      copying(
        phase: TransferPhase.finishing,
        stage: 'OneDrive yüklemeyi tamamlıyor',
      ),
      route: route,
    );
    expect(find.text('süre bilinmiyor'), findsOneWidget);
    expect(find.textContaining('yaklaşık'), findsNothing);
    expect(find.textContaining('OneDrive yüklemeyi tamamlıyor'), findsWidgets);
  });

  testWidgets('a finished operation shows %100 on one line', (tester) async {
    await show(
      tester,
      TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.completed,
        overallBytesTransferred: 10,
        overallTotalBytes: 10,
      ),
      route: route,
    );
    final percent = find.text('%100');
    expect(percent, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(percent);
    expect(
      paragraph.size.width,
      greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity)),
      reason: 'the figure must fit whole: not wrapped, not clipped',
    );
  });

  testWidgets('the panel keeps one height for the whole copy, so the '
      'window above it does not jump from file to file', (tester) async {
    TransferProgress step({
      TransferPhase? phase,
      int fileBytes = 50,
      int fileTotal = 100,
      double speed = 2048,
      bool preparing = false,
    }) => TransferProgress(
      operation: TransferOperation.copy,
      state: TransferState.inProgress,
      bytesTransferred: fileBytes,
      totalBytes: fileTotal,
      overallBytesTransferred: 300,
      overallTotalBytes: 1000,
      filesTransferred: 3,
      totalFiles: 12,
      speed: speed,
      phase: phase,
      isPreparing: preparing,
    );

    final heights = <String, double>{};
    final steps = {
      'transfer': step(),
      'between files (size not known yet)': step(fileBytes: 0, fileTotal: 0),
      'server finishing': step(phase: TransferPhase.finishing),
      'verifying': step(phase: TransferPhase.verifying),
      'no speed yet': step(speed: 0),
      'paused': step().copyWith(isPaused: true),
    };
    for (final entry in steps.entries) {
      await show(tester, entry.value, route: route);
      heights[entry.key] = tester
          .getSize(find.byType(OperationProgressPanel))
          .height;
    }
    expect(
      heights.values.toSet(),
      hasLength(1),
      reason: 'heights per step: $heights',
    );
  });

  testWidgets('during the transfer the estimate is shown', (tester) async {
    await show(tester, copying(), route: route);
    expect(find.text('yaklaşık 1 dk 5 sn'), findsOneWidget);
  });

  testWidgets('without a known route the panel still works', (tester) async {
    await show(tester, copying());
    expect(find.text('Aktarım'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('phase steps before the current one are done, later ones pending', () {
    expect(
      phaseStepState(TransferPhase.finishing, TransferPhase.preparing),
      PhaseStepState.done,
    );
    expect(
      phaseStepState(TransferPhase.finishing, TransferPhase.finishing),
      PhaseStepState.active,
    );
    expect(
      phaseStepState(TransferPhase.finishing, TransferPhase.verifying),
      PhaseStepState.pending,
    );
  });

  test('the route comes from the running job of the same kind', () {
    const jobs = [
      OperationJobSnapshot(
        id: 'a',
        type: OperationType.delete,
        label: 'Silme',
        state: OperationJobState.running,
        sourceProviderId: 'smb-1',
      ),
      OperationJobSnapshot(
        id: 'b',
        type: OperationType.copy,
        label: 'Kopyalama',
        state: OperationJobState.queued,
        sourceProviderId: 'x',
        targetProviderId: 'y',
      ),
      OperationJobSnapshot(
        id: 'c',
        type: OperationType.copy,
        label: 'Kopyalama',
        state: OperationJobState.running,
        sourceProviderId: 'local',
        targetProviderId: 'onedrive-1',
      ),
    ];
    final ids = activeRouteIds(jobs, TransferOperation.copy);
    expect(ids?.source, 'local');
    expect(ids?.target, 'onedrive-1');
    expect(activeRouteIds(jobs, TransferOperation.move), isNull);
  });

  testWidgets('a failure can be taken to the assistant and closed', (
    tester,
  ) async {
    var explained = 0;
    var dismissed = 0;
    await show(
      tester,
      TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.failed,
        error: 'HTTP 423 Locked',
      ),
      onExplain: () => explained++,
      onDismiss: () => dismissed++,
    );

    await tester.tap(find.byKey(const ValueKey('progress-explain')));
    await tester.tap(find.byKey(const ValueKey('progress-dismiss')));

    expect(find.text('Asistana sor'), findsOneWidget);
    expect((explained, dismissed), (1, 1));
  });

  testWidgets('without the assistant a failure has no such buttons', (
    tester,
  ) async {
    await show(
      tester,
      TransferProgress(
        operation: TransferOperation.copy,
        state: TransferState.failed,
        error: 'HTTP 423 Locked',
      ),
    );

    expect(find.byKey(const ValueKey('progress-explain')), findsNothing);
    expect(find.byKey(const ValueKey('progress-dismiss')), findsNothing);
  });
}
