// "Mark all as read" has to say when it fails.
//
// The resident inbox had no try/catch at all (an offline tap produced an
// unhandled async error, the unread count just never moved and the button
// looked inert) and the staff inbox caught with `catch (_) {}`, which made a
// failed mark-all indistinguishable from a successful one.
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/screens/resident/resident_lists.dart';
import 'package:barangay_flow/screens/staff/staff_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _offline = "Couldn't reach the server.";

Map<String, dynamic> _notif({required bool read}) => {
      'id': 1,
      'title': 'Request under review',
      'body': 'Your Barangay Clearance is now Under Review.',
      'request_id': 7,
      'is_read': read,
      'created_at': '2026-10-17T09:00:00',
    };

class _InboxApi extends ApiClient {
  _InboxApi({this.markAllFails = true})
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  final bool markAllFails;
  bool markedAll = false;

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/notifications') {
      return {
        'success': true,
        'data': {
          'items': [_notif(read: markedAll)],
          'unread_count': markedAll ? 0 : 1,
        },
      };
    }
    return {'success': true, 'data': []};
  }

  @override
  Future<dynamic> post(String path, [Map<String, dynamic>? data]) async {
    if (path == '/api/notifications/read-all') {
      if (markAllFails) throw ApiException(_offline, 503);
      markedAll = true;
      return {'success': true, 'data': {}};
    }
    return {'success': true, 'data': {}};
  }

  @override
  Future<dynamic> patch(String path, [Map<String, dynamic>? data]) async =>
      {'success': true, 'data': {}};
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(clearApiCache);

  testWidgets('the resident inbox reports a failed mark-all', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: NotificationsScreen(
          api: _InboxApi(),
          onNavigate: (_, {docId, requestId, refNo, draftId}) {},
        ),
      ),
    ));
    await _settle(tester);
    expect(find.text('1 UNREAD'), findsOneWidget);

    await tester.tap(find.text('Mark all as read'));
    await _settle(tester);

    expect(find.text(_offline), findsOneWidget,
        reason: 'the tap used to throw into the void');
    // And it did not pretend to succeed.
    expect(find.text('1 UNREAD'), findsOneWidget);
  });

  testWidgets('the staff inbox reports a failed mark-all', (tester) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StaffNotificationsPage(
          api: _InboxApi(),
          onNavigate: (_, {requestId, residentId}) {},
          onBack: () {},
        ),
      ),
    ));
    await _settle(tester);

    await tester.tap(find.text('Mark all as read'));
    await _settle(tester);

    expect(find.text(_offline), findsOneWidget,
        reason: 'catch (_) {} made the failure invisible');
  });

  testWidgets('a working mark-all still flips the rows without a snackbar',
      (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: NotificationsScreen(
          api: _InboxApi(markAllFails: false),
          onNavigate: (_, {docId, requestId, refNo, draftId}) {},
        ),
      ),
    ));
    await _settle(tester);

    await tester.tap(find.text('Mark all as read'));
    await _settle(tester);

    expect(find.text('ALL CAUGHT UP'), findsOneWidget);
    expect(find.text(_offline), findsNothing);
  });
}