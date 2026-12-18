import 'package:fir_file_manager/core/storage/providers/cloud/paged_fetch.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('collectAllPages', () {
    test('returns the only page when the server has no more data', () async {
      var calls = 0;
      final items = await collectAllPages<int>((page) async {
        calls++;
        return const PagedResult(items: [1, 2, 3], hasMore: false);
      });
      expect(items, [1, 2, 3]);
      expect(calls, 1);
    });

    test('follows every page until hasMore becomes false', () async {
      final seen = <int>[];
      final items = await collectAllPages<String>((page) async {
        seen.add(page);
        return PagedResult(
          items: ['p$page-a', 'p$page-b'],
          hasMore: page < 2,
        );
      });
      expect(seen, [0, 1, 2]);
      expect(items, ['p0-a', 'p0-b', 'p1-a', 'p1-b', 'p2-a', 'p2-b']);
    });

    test('empty first page stops immediately', () async {
      var calls = 0;
      final items = await collectAllPages<int>((_) async {
        calls++;
        return const PagedResult(items: [], hasMore: false);
      });
      expect(items, isEmpty);
      expect(calls, 1);
    });

    test('misbehaving server that always says hasMore hits maxPages', () async {
      await expectLater(
        collectAllPages<int>(
          (_) async => const PagedResult(items: [1], hasMore: true),
          maxPages: 5,
        ),
        throwsA(isA<StateError>()),
      );
    });
  });
}
