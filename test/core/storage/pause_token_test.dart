import 'dart:async';

import 'package:fir_file_manager/core/storage/models/pause_token.dart';
import 'package:fir_file_manager/core/storage/models/transfer_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PauseToken', () {
    test('initial state is not paused', () {
      final token = PauseToken();
      expect(token.isPaused, isFalse);
    });

    test('pause and resume toggle state and notify listeners', () {
      final token = PauseToken();
      final states = <bool>[];
      token.addListener(states.add);

      token.pause();
      expect(token.isPaused, isTrue);
      expect(states, [true]);

      // Repeated pause does not trigger duplicate notification
      token.pause();
      expect(states, [true]);

      token.resume();
      expect(token.isPaused, isFalse);
      expect(states, [true, false]);

      // Repeated resume does not trigger duplicate notification
      token.resume();
      expect(states, [true, false]);
    });

    test('toggle flips paused state', () {
      final token = PauseToken();
      token.toggle();
      expect(token.isPaused, isTrue);
      token.toggle();
      expect(token.isPaused, isFalse);
    });

    test('waitWhilePaused unblocks when resumed', () async {
      final token = PauseToken();
      var resumed = false;

      token.pause();
      unawaited(
        token.waitWhilePaused().then((_) {
          resumed = true;
        }),
      );

      // Yield event loop
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(resumed, isFalse);

      token.resume();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(resumed, isTrue);
    });

    test('waitWhilePaused completes immediately when not paused', () async {
      final token = PauseToken();
      await expectLater(token.waitWhilePaused(), completes);
    });

    test('CancelToken delegates pause state and waitWhilePaused', () async {
      final pauseToken = PauseToken();
      final cancelToken = CancelToken(pauseToken: pauseToken);

      expect(cancelToken.isPaused, isFalse);

      pauseToken.pause();
      expect(cancelToken.isPaused, isTrue);

      var resumed = false;
      unawaited(
        cancelToken.waitWhilePaused().then((_) {
          resumed = true;
        }),
      );

      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(resumed, isFalse);

      pauseToken.resume();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(resumed, isTrue);
    });
  });
}
