// The page skeleton showed up mid-transition because every page fetches in
// initState and renders a ShimmerCard while pending. This cache is what
// keeps a revisited page out of that loading state, so these tests pin
// both halves: it dedupes/returns cached results, and invalidation drops
// them again when data changes.
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(clearApiCache);
  tearDown(clearApiCache);

  test('returns the cached future instead of calling the loader again',
      () {
    var calls = 0;
    Future<int> load() async {
      calls++;
      return 1;
    }

    final first = fetch('/api/requests?page=1', load);
    final second = fetch('/api/requests?page=1', load);

    expect(identical(first, second), isTrue);
    expect(calls, 1);
  });

  test('different keys are cached independently', () async {
    final keys = <String>[];
    Future<String> load(String path) async {
      keys.add(path);
      return path;
    }

    await fetch('/api/requests?page=1', () => load('a'));
    await fetch('/api/requests?page=2', () => load('b'));

    expect(keys, ['a', 'b']);
    expect(apiCacheLength(), 2);
  });

  test('a failed request is not cached, so the page can retry', () async {
    var attempts = 0;
    Future<int> load() async {
      attempts++;
      if (attempts == 1) throw Exception('network down');
      return 7;
    }

    await expectLater(
      fetch('/api/requests', load),
      throwsA(isA<Exception>()),
    );
    expect(apiCacheLength(), 0);

    expect(await fetch('/api/requests', load), 7);
    expect(attempts, 2);
  });

  test('invalidateApiCache drops a prefix and its descendants', () async {
    await fetch('/api/requests', () async => 'all');
    await fetch('/api/requests?status=Submitted', () async => 'filtered');
    await fetch('/api/requests/42', () async => 'detail');
    await fetch('/api/requests/42/history', () async => 'history');
    await fetch('/api/document-types', () async => 'types');

    // A status change invalidates the whole resource, not one page of it.
    invalidateApiCache('/api/requests');

    expect(apiCacheLength(), 1);
    expect(await fetch('/api/requests', () async => 'again'), 'again');
  });

  test('clearApiCache empties everything (sign-out)', () async {
    await fetch('/api/requests', () async => 'a');
    await fetch('/api/admin/staff', () async => 'b');

    clearApiCache();

    expect(apiCacheLength(), 0);
  });
}
