/// Minimal bounded-concurrency helper shared by transfer paths (inventory
/// walks, manifest leaf copies, multipart part uploads).
///
/// The Dart isolate event loop is single-threaded, so the shared cursor needs
/// no lock; `limit` workers pull the next index only after the previous item
/// completed. Order of completion is unspecified; item order is only
/// guaranteed to match [items] when [limit] is 1.
library;

/// Runs [work] for every item in [items] with at most [limit] in flight.
///
/// Exceptions from [work] stop the pool and are rethrown to the caller of the
/// first failure; already-started items still run to completion because their
/// external work (an HTTP request) cannot be recalled. Use a cancel token
/// inside [work] for cooperative cancellation.
Future<void> runWithConcurrency<T>(
  List<T> items,
  int limit,
  Future<void> Function(T item) work,
) async {
  if (items.isEmpty) return;
  final workerCount = limit < 1 ? 1 : (limit < items.length ? limit : items.length);
  var nextIndex = 0;
  Object? firstError;
  StackTrace? firstStackTrace;

  Future<void> worker() async {
    while (true) {
      final index = nextIndex++;
      if (index >= items.length) return;
      if (firstError != null) return;
      try {
        await work(items[index]);
      } catch (error, stackTrace) {
        firstError ??= error;
        firstStackTrace ??= stackTrace;
        return;
      }
    }
  }

  await Future.wait(List.generate(workerCount, (_) => worker()));
  if (firstError != null) {
    Error.throwWithStackTrace(firstError!, firstStackTrace!);
  }
}
