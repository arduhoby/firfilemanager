import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TransferProgress running({
    TransferPhase? phase,
    bool isPreparing = false,
    String? stage,
  }) => TransferProgress(
    operation: TransferOperation.copy,
    state: TransferState.inProgress,
    overallBytesTransferred: 40,
    overallTotalBytes: 100,
    speed: 10,
    isPreparing: isPreparing,
    phase: phase,
    stage: stage,
  );

  test('without an explicit phase, scanning is preparing and bytes are '
      'the transfer', () {
    expect(running(isPreparing: true).currentPhase, TransferPhase.preparing);
    expect(running().currentPhase, TransferPhase.transferring);
    expect(running().phase, isNull);
  });

  test('an explicit phase wins and survives copyWith', () {
    final finishing = running(phase: TransferPhase.finishing);
    expect(finishing.currentPhase, TransferPhase.finishing);
    expect(
      finishing.copyWith(operation: TransferOperation.move).phase,
      TransferPhase.finishing,
    );
    expect(
      finishing.copyWith(phase: TransferPhase.verifying).phase,
      TransferPhase.verifying,
    );
  });

  test('no time estimate while the server finishes or the engine verifies', () {
    expect(running().estimatedRemaining, const Duration(seconds: 6));
    expect(running(phase: TransferPhase.finishing).estimatedRemaining, isNull);
    expect(running(phase: TransferPhase.verifying).estimatedRemaining, isNull);
    expect(running(isPreparing: true).estimatedRemaining, isNull);
  });
}
