import 'dart:async';

/// A token that can be used to temporarily pause and resume an ongoing transfer operation.
class PauseToken {
  bool _isPaused = false;
  Completer<void>? _completer;
  final List<void Function(bool isPaused)> _listeners = [];

  /// Whether the operation is currently paused.
  bool get isPaused => _isPaused;

  /// Temporarily pauses the operation.
  void pause() {
    if (_isPaused) return;
    _isPaused = true;
    _completer = Completer<void>();
    _notifyListeners();
  }

  /// Resumes the operation from where it was paused.
  void resume() {
    if (!_isPaused) return;
    _isPaused = false;
    _completer?.complete();
    _completer = null;
    _notifyListeners();
  }

  /// Toggles between paused and running states.
  void toggle() {
    if (_isPaused) {
      resume();
    } else {
      pause();
    }
  }

  /// Waits until the operation is resumed if it is currently paused.
  Future<void> waitWhilePaused() async {
    if (_isPaused && _completer != null) {
      await _completer!.future;
    }
  }

  /// Adds a listener for pause/resume state changes.
  void addListener(void Function(bool isPaused) listener) {
    _listeners.add(listener);
  }

  /// Removes a listener.
  void removeListener(void Function(bool isPaused) listener) {
    _listeners.remove(listener);
  }

  void _notifyListeners() {
    for (final listener in List.of(_listeners)) {
      listener(_isPaused);
    }
  }
}
