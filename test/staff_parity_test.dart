// Staff parity: full-pipeline Status history + live bell + inbox (offline).
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/screens/staff/staff_chrome.dart';
import 'package:barangay_flow/screens/staff/staff_pages.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:barangay_flow/widgets/async_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/display_date.dart';

/// Timeline node labels render at 11px; status chips render at 9px.
Finder tnode(String s) => find.byWidgetPredicate(
    (w) => w is Text && w.data == s && (w.style?.fontSize ?? 0) == 12);

/// Orange unread dot: accent circle + 2px white border.
Finder bellDot() {
  bool isDot(BoxDecoration d) {
    final b = d.border;
    return d.shape == BoxShape.circle &&
        d.color == AppTokens.accent &&
        b is Border &&
        b.top.color == Colors.white &&
        b.top.width == 2.0;
  }

  return find.byWidgetPredicate((w) =>
      w is Container &&
      w.decoration is BoxDecoration &&
      isDot(w.decoration as BoxDecoration));
}

Map<String, dynamic> _notif(int id, String title,
        {bool read = false, int? requestId}) =>
    {
      'id': id,
      'title': title,
      'body': 'Body of $title',
      'is_read': read,
      'request_id': requestId,
      'created_at': '2026-10-17T09:00:00',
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

class _FakeStaffApi extends ApiClient {
  _FakeStaffApi(
      {required this.detail,
      required this.history,
      required this.notifs})
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  final Map<String, dynamic> detail;
  final List<Map<String, dynamic>> history;
  final List<Map<String, dynamic>> notifs;
  final List<String> patched = [];
  final List<String> posted = [];

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/requests/9') {
      return {'success': true, 'data': detail};
    }
    if (path == '/api/requests/9/history') {
      return {'success': true, 'data': history};
    }
    if (path == '/api/notifications') {
      return {
        'success': true,
        'data': {
          'items': notifs,
          'unread_count':
              notifs.where((n) => n['is_read'] != true).length,
        },
      };
    }
    throw ApiException('not found', 404);
  }

  @override
  Future<dynamic> patch(String path, [Map<String, dynamic>? data]) async {
    patched.add(path);
    final m = RegExp(r'/api/notifications/(\d+)/read').firstMatch(path);
    if (m != null) {
      final id = int.parse(m.group(1)!);
      final n = notifs.where((e) => e['id'] == id);
      if (n.isNotEmpty) n.first['is_read'] = true;
    }
    return {'success': true};
  }

  @override
  Future<dynamic> post(String path, [Map<String, dynamic>? data]) async {
    posted.add(path);
    if (path == '/api/notifications/read-all') {
      for (final n in notifs) {
        n['is_read'] = true;
      }
    }
    return {'success': true};
  }
}

_FakeStaffApi _reviewApi() => _FakeStaffApi(
      detail: {
        'id': 9,
        'reference_number': 'BF-2026-00009',
        'document_type_id': 1,
        'document_type': 'Barangay Clearance',
        'purpose': 'Staff review test',
        'request_type': 'Employment',
        'status': 'Ready for Pickup',
        'staff_remarks': null,
        'pickup_instructions': 'Window 3',
        'created_at': '2026-10-16T16:56:08.718757',
        'updated_at': '2026-10-17T17:59:42.569853',
        'attachments': [],
      },
      history: [
        _hist('None', 'Submitted', '2026-10-16T16:56:08.718757'),
        _hist('Submitted', 'Under Review', '2026-10-16T17:47:55.024555'),
        _hist('Under Review', 'Processing', '2026-10-16T17:58:25.856353'),
        _hist('Processing', 'Ready for Pickup', '2026-10-17T17:59:42.569853'),
      ],
      notifs: [],
    );

Future<void> _pumps(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUp(clearApiCache);

  testWidgets('staff Status history shows the full pipeline',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StaffReviewPage(
          api: _reviewApi(),
          requestId: 9,
          onNavigate: (_, {requestId, residentId}) {},
          refreshTick: 0,
        ),
      ),
    ));
    await _pumps(tester);

    expect(find.text('Status history'), findsOneWidget);
    for (final s in [
      'Submitted',
      'Under Review',
      'Processing',
      'Ready for Pickup',
      'Completed',
    ]) {
      expect(tnode(s), findsOneWidget, reason: 'missing node $s');
    }
    // Only Completed is still upcoming.
    expect(find.text('Pending'), findsOneWidget);
    // Raw ISO timestamps are never shown.
    expect(find.textContaining('2026-10-16T'), findsNothing);
    expect(find.textContaining('T17:59'), findsNothing);
    // Human-readable local date for the newest transition.
    expect(
      find.textContaining(shownDate('2026-10-17T17:59:42.569853')),
      findsWidgets,
    );
  });

  testWidgets('staff header bell dot reflects unread, tap fires',
      (tester) async {
    var tapped = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StaffHeader(
          title: 'Requests',
          subtitle: 'sub',
          onNotifications: () => tapped = true,
          hasUnread: true,
        ),
      ),
    ));
    await tester.pump();
    expect(bellDot(), findsOneWidget);
    await tester.tap(find.byIcon(Icons.notifications_outlined));
    await tester.pump();
    expect(tapped, isTrue);
  });

  testWidgets('staff header hides dot when all read', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StaffHeader(
          title: 'Requests',
          subtitle: 'sub',
          onNotifications: () {},
          hasUnread: false,
        ),
      ),
    ));
    await tester.pump();
    expect(bellDot(), findsNothing);
  });

  testWidgets('staff inbox lists, opens review, marks read', (tester) async {
    final api = _FakeStaffApi(detail: {}, history: [], notifs: [
      _notif(1, 'New submission', requestId: 9),
      _notif(2, 'Old note', read: true),
    ]);
    String? view;
    int? rid;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StaffNotificationsPage(
          api: api,
          onNavigate: (v, {requestId, residentId}) {
            view = v;
            rid = requestId;
          },
          onBack: () {},
        ),
      ),
    ));
    await _pumps(tester);

    expect(find.text('1 unread'), findsOneWidget);
    expect(find.text('New submission'), findsOneWidget);

    final row = find.text('New submission');
    await tester.ensureVisible(row);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(row);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(
        api.patched.contains('/api/notifications/1/read'), isTrue);
    expect(view, 'review');
    expect(rid, 9);
    // Flush the reload's entrance timers before teardown.
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('staff inbox mark-all-read clears the action', (tester) async {
    final api = _FakeStaffApi(detail: {}, history: [], notifs: [
      _notif(1, 'New submission', requestId: 9),
    ]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StaffNotificationsPage(
          api: api,
          onNavigate: (_, {requestId, residentId}) {},
          onBack: () {},
        ),
      ),
    ));
    await _pumps(tester);
    expect(find.text('Mark all as read'), findsOneWidget);

    await tester.tap(find.text('Mark all as read'));
    await _pumps(tester);
    expect(api.posted.contains('/api/notifications/read-all'), isTrue);
    expect(find.text('Mark all as read'), findsNothing);
    expect(find.text('All caught up'), findsOneWidget);
    // Flush the reload's entrance timers before teardown.
    await tester.pump(const Duration(milliseconds: 500));
  });

  testWidgets('staff inbox empty state when no rows', (tester) async {
    final api = _FakeStaffApi(detail: {}, history: [], notifs: []);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StaffNotificationsPage(
          api: api,
          onNavigate: (_, {requestId, residentId}) {},
          onBack: () {},
        ),
      ),
    ));
    await _pumps(tester);
    expect(find.text(EmptyCopy.nothingYet), findsOneWidget);
    // Empty state is horizontally centered in the panel, not pinned left.
    final iconDx =
        tester.getCenter(find.byIcon(Icons.notifications_outlined)).dx;
    expect((iconDx - 400).abs(), lessThan(2));
  });
}
