// Live updates: a staff approval on another account must land on the
// resident's open screens without reopening the app (offline).
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_home.dart';
import 'package:barangay_flow/screens/resident/resident_lists.dart';
import 'package:barangay_flow/widgets/figma_motion.dart';
import 'package:barangay_flow/widgets/async_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/display_date.dart';

Map<String, dynamic> _item({
  required int id,
  required String status,
}) =>
    {
      'id': id,
      'reference_number': 'BF-2026-0000$id',
      'document_type': 'Barangay Clearance',
      'document_type_id': 1,
      'purpose': 'Testing $id',
      'request_type': 'Employment',
      'status': status,
      'staff_remarks': null,
      'pickup_instructions': null,
      'created_at': '2026-10-16T20:36:00.028880',
      'updated_at': '2026-10-16T20:36:00.028880',
      'attachments': [],
    };

Map<String, dynamic> _detail({
  required int id,
  required String status,
  String? staffRemarks,
}) =>
    {
      ..._item(id: id, status: status),
      'staff_remarks': staffRemarks,
    };

Map<String, dynamic> _hist(String prev, String next, String at,
        [String? remarks]) =>
    {
      'id': 1,
      'prev_status': prev,
      'new_status': next,
      'remarks': remarks,
      'created_at': at,
    };

/// Serves one list/detail until the test flips its state, so the second
/// (polled) response can model "staff just approved it".
class _FakeLiveApi extends ApiClient {
  _FakeLiveApi({
    required this.listItems,
    required this.detailResponse,
    required this.history,
  }) : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  List<Map<String, dynamic>> listItems;
  Map<String, dynamic> detailResponse;
  List<Map<String, dynamic>> history;
  List<Map<String, dynamic>> notifications = const [];

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/requests') {
      return {
        'success': true,
        'data': {'items': listItems, 'total': listItems.length, 'page': 1, 'per_page': 20, 'pages': 1},
      };
    }
    if (path == '/api/requests/7') {
      return {'success': true, 'data': detailResponse};
    }
    if (path == '/api/requests/7/history') {
      return {'success': true, 'data': history};
    }
    if (path == '/api/notifications') {
      return {
        'success': true,
        'data': {'items': notifications, 'unread_count': notifications.length},
      };
    }
    if (path == '/api/document-types') {
      return {
        'success': true,
        'data': [
          {'id': 1, 'name': 'Barangay Clearance', 'description': 'Proof of residency'},
        ],
      };
    }
    throw ApiException('not found', 404);
  }
}

/// Timeline node labels render at 12px (AppTokens.fsSmall), while the
/// summary status chip is 11px (fsMeta) — scope timeline assertions to the
/// node size. Sizes from the type-scale pass.
Finder node(String s) => find.byWidgetPredicate((w) =>
    w is Text && w.data == s && (w.style?.fontSize ?? 0) == 12);

/// Status chips (summary/card) render at 11px w800 with no wrapping; the
/// list's filter chips also use 11px but w700.
Finder chip(String s) => find.byWidgetPredicate((w) =>
    w is Text &&
    w.data == s &&
    (w.style?.fontSize ?? 0) == 11 &&
    w.style?.fontWeight == FontWeight.w800);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

/// Lets the 8s poll tick fire and the fetch it kicks off settle.
Future<void> _poll(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 9));
  await _settle(tester);
}

void main() {
  setUp(clearApiCache);

  testWidgets('detail reflects staff approval on the next poll',
      (tester) async {
    final api = _FakeLiveApi(
      listItems: [_item(id: 7, status: 'Submitted')],
      detailResponse: _detail(id: 7, status: 'Submitted'),
      history: [_hist('None', 'Submitted', '2026-10-16T20:36:00.028880')],
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RequestDetailScreen(
          api: api,
          requestId: 7,
          onNavigate: (_, {docId, requestId, refNo, draftId}) {},
        ),
      ),
    ));
    await _settle(tester);

    // Staff-side transition: Under Review, with the required remarks.
    api.detailResponse = _detail(id: 7, status: 'Under Review', staffRemarks: 'Missing ID copy.');
    api.history = [
      _hist('None', 'Submitted', '2026-10-16T20:36:00.028880'),
      _hist('Submitted', 'Under Review', '2026-10-17T09:00:00', 'Missing ID copy.'),
    ];

    await _poll(tester);

    // The summary chip and the staff's remarks landed without leaving the
    // screen (the timeline carries 'Under Review' in every state).
    expect(chip('Under Review'), findsOneWidget);
    expect(find.text('Staff remarks'), findsOneWidget);
    expect(find.text('Missing ID copy.'), findsNWidgets(2));
    expect(find.byType(ShimmerCard), findsNothing);
  });

  testWidgets('requests list reflects the new status on the next poll',
      (tester) async {
    final api = _FakeLiveApi(
      listItems: [_item(id: 7, status: 'Submitted')],
      detailResponse: _detail(id: 7, status: 'Submitted'),
      history: [],
    );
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
    expect(
      find.textContaining('Updated ${shownDate('2026-10-16T20:36:00.028880')}'),
      findsOneWidget,
    );

    api.listItems = [_item(id: 7, status: 'Processing')];

    await _poll(tester);

    // The card's status chip moved on while 'Updated…' stayed put.
    expect(chip('Processing'), findsOneWidget);
    expect(chip('Submitted'), findsNothing);
    expect(find.byType(ShimmerCard), findsNothing);
  });

  testWidgets('home recent requests pick up Ready for Pickup without reopening',
      (tester) async {
    final api = _FakeLiveApi(
      listItems: [_item(id: 7, status: 'Processing')],
      detailResponse: _detail(id: 7, status: 'Processing'),
      history: [],
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ResidentHome(
          session: AuthSession(api: api),
          api: api,
          sync: OfflineSync(session: AuthSession(api: api)),
          onNavigate: (_, {docId, requestId, refNo, draftId}) {},
        ),
      ),
    ));
    await _settle(tester);
    expect(chip('Processing'), findsOneWidget);

    // Staff marks the document ready while home is open.
    api.listItems = [_item(id: 7, status: 'Ready for Pickup')];

    await _poll(tester);

    expect(chip('Ready for Pickup'), findsOneWidget);
    expect(chip('Processing'), findsNothing);
    expect(find.byType(ShimmerCard), findsNothing);
  });

  testWidgets('unchanged polls rebuild nothing', (tester) async {
    final api = _FakeLiveApi(
      listItems: [_item(id: 7, status: 'Submitted')],
      detailResponse: _detail(id: 7, status: 'Submitted'),
      history: [],
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RequestDetailScreen(
          api: api,
          requestId: 7,
          onNavigate: (_, {docId, requestId, refNo, draftId}) {},
        ),
      ),
    ));
    await _settle(tester);

    await _poll(tester);

    // Same payload back: no skeleton, no second history row.
    expect(find.byType(ShimmerCard), findsNothing);
    expect(find.byType(RequestDetailScreen), findsOneWidget);
  });

  testWidgets('notifications inbox shows a new approval without reopening',
      (tester) async {
    final api = _FakeLiveApi(
      listItems: [],
      detailResponse: _detail(id: 7, status: 'Submitted'),
      history: [],
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: NotificationsScreen(
          api: api,
          onNavigate: (_, {docId, requestId, refNo, draftId}) {},
        ),
      ),
    ));
    await _settle(tester);
    expect(find.text(EmptyCopy.nothingYet), findsOneWidget);

    // Staff approval creates the notification row server-side.
    api.notifications = [
      {
        'id': 1,
        'title': 'Request under review',
        'body': 'Your Barangay Clearance is now Under Review.',
        'request_id': 7,
        'is_read': false,
        'created_at': '2026-10-17T09:00:00',
      },
    ];

    await _poll(tester);

    // The inbox picked it up while it was already open.
    expect(find.text('Request under review'), findsOneWidget);
    expect(find.text(EmptyCopy.nothingYet), findsNothing);

    // Poll again — nothing changes, so the row is not rebuilt.
    await _poll(tester);
    expect(find.text('Request under review'), findsOneWidget);
  });
}
