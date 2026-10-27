// My Requests pagination: a fixed page size, working pager controls, and a
// page-aware cache key so Next never re-serves the previous page's future.
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_lists.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _item(int id) => {
      'id': id,
      'reference_number': 'BF-2026-${id.toString().padLeft(5, '0')}',
      'document_type': 'Barangay Clearance',
      'document_type_id': 1,
      'purpose': 'Testing',
      'request_type': 'Employment',
      'status': 'Submitted',
      'staff_remarks': null,
      'pickup_instructions': null,
      'created_at': '2026-10-16T20:36:00.028880',
      'updated_at': '2026-10-16T20:36:00.028880',
      'attachments': [],
    };

class _PagingApi extends ApiClient {
  _PagingApi(this.total)
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  final int total;

  /// Every /api/requests query, in order, so the test can assert the page
  /// and page size the screen actually sent.
  final requests = <Map<String, String>>[];

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/requests') {
      final q = <String, String>{...?query};
      requests.add(q);
      final page = int.parse(q['page'] ?? '1');
      final perPage = int.parse(q['per_page'] ?? '10');
      final start = (page - 1) * perPage;
      final end = (start + perPage).clamp(0, total);
      return {
        'success': true,
        'data': {
          'items': [
            for (var i = start; i < end; i++) _item(i + 1),
          ],
          'total': total,
          'page': page,
          'per_page': perPage,
          'pages': (total + perPage - 1) ~/ perPage,
        },
      };
    }
    if (path == '/api/notifications') {
      return {
        'success': true,
        'data': {'items': <dynamic>[], 'unread_count': 0},
      };
    }
    throw ApiException('not found', 404);
  }
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _pumpList(WidgetTester tester, _PagingApi api) async {
  // Tall viewport so all ten cards and the pager are on screen: the test is
  // about paging, not scrolling.
  tester.view.physicalSize = const Size(500, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: RequestListScreen(
        api: api,
        sync: OfflineSync(session: AuthSession(api: api)),
        onNavigate: (_, {docId, requestId, refNo, draftId}) {},
      ),
    ),
  ));
  await _settle(tester);
}

/// Unmount the page so its poll timers stop before the test framework checks
/// for pending timers, then let any exit/settle animation finish.
Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUp(clearApiCache);

  testWidgets('shows ten per page and Next loads the next page',
      (tester) async {
    final api = _PagingApi(23);
    await _pumpList(tester, api);

    expect(find.text('BF-2026-00001'), findsOneWidget);
    expect(find.text('BF-2026-00010'), findsOneWidget);
    expect(find.text('BF-2026-00011'), findsNothing);
    expect(find.text('Page 1 of 3 · 23 total'), findsOneWidget);
    expect(api.requests.single['per_page'], '10');
    expect(api.requests.single['page'], '1');

    final next = find.byTooltip('Next page');
    await tester.tap(next);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));

    // Page 2 holds 11–20: the old page's future must not be reused.
    expect(find.text('BF-2026-00011'), findsOneWidget);
    expect(find.text('BF-2026-00020'), findsOneWidget);
    expect(find.text('BF-2026-00001'), findsNothing);
    expect(find.text('Page 2 of 3 · 23 total'), findsOneWidget);
    expect(api.requests.last['page'], '2');
    expect(api.requests.last['per_page'], '10');

    await _dispose(tester);
  });

  testWidgets('changing the filter returns to page one', (tester) async {
    final api = _PagingApi(23);
    await _pumpList(tester, api);

    final next = find.byTooltip('Next page');
    await tester.tap(next);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Page 2 of 3 · 23 total'), findsOneWidget);

    final underReview = find.text('Under Review');
    await tester.ensureVisible(underReview);
    await tester.pump();
    await tester.tap(underReview);
    await tester.pump();
    await _settle(tester);

    expect(api.requests.last['page'], '1');
    expect(find.text('Page 1 of 3 · 23 total'), findsOneWidget);

    await _dispose(tester);
  });

  testWidgets('a short list has no pager at all', (tester) async {
    final api = _PagingApi(4);
    await _pumpList(tester, api);

    expect(find.text('BF-2026-00004'), findsOneWidget);
    expect(find.textContaining('Page 1 of'), findsNothing);
    expect(find.byTooltip('Next page'), findsNothing);
    expect(find.byTooltip('Previous page'), findsNothing);

    await _dispose(tester);
  });
}
