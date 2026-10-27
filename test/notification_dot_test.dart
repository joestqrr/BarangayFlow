// Notification bell dot reflects the real unread count (offline).
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_app.dart';
import 'package:barangay_flow/screens/resident/resident_home.dart';
import 'package:barangay_flow/screens/resident/resident_lists.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:barangay_flow/widgets/phone_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The screens never start the outbox here, so an empty queue is enough.
OfflineSync _sync([ApiClient? api]) => OfflineSync(session: AuthSession(api: api));


/// The orange unread dot: 8px accent circle with a 2px white border.
/// (The home hero uses accent circles too, but with different sizes and
/// borders, so this signature is unique to the bell dot.)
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

class _FakeBellApi extends ApiClient {
  _FakeBellApi({required this.unread})
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');
  int unread;

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/document-types') {
      return {
        'success': true,
        'data': [
          {'id': 1, 'name': 'Barangay Clearance', 'description': 'desc'}
        ],
      };
    }
    if (path == '/api/requests') {
      return {
        'success': true,
        'data': {'items': [], 'total': 0, 'page': 1, 'per_page': 5, 'pages': 0},
      };
    }
    if (path == '/api/notifications') {
      return {
        'success': true,
        'data': {'items': [], 'unread_count': unread},
      };
    }
    throw ApiException('not found', 404);
  }
}

Future<AuthSession> _session() async {
  SharedPreferences.setMockInitialValues({
    'bf_token': 't',
    'bf_user': jsonEncode({
      'email': 'maria.santos@example.com',
      'role': 'resident',
      'profile': {'full_name': 'Maria Santos'},
    }),
  });
  final s = AuthSession();
  await s.load();
  return s;
}

Future<void> _pumps(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUp(clearApiCache);

  testWidgets('header shows no dot without unread', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MobileHeader(onNotifications: () {}, hasUnread: false),
      ),
    ));
    await tester.pump();
    expect(bellDot(), findsNothing);
  });

  testWidgets('header shows dot with unread', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: MobileHeader(onNotifications: () {}, hasUnread: true),
      ),
    ));
    await tester.pump();
    expect(bellDot(), findsOneWidget);
  });

  testWidgets('home bell reflects unread count', (tester) async {
    final session = await _session();
    void nav(String v, {int? docId, int? requestId, String? refNo, String? draftId}) {}
    final ResidentNav onNav = nav;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ResidentHome(
            session: session,
            api: _FakeBellApi(unread: 2),
            sync: _sync(),
            onNavigate: onNav),
      ),
    ));
    await _pumps(tester);
    expect(bellDot(), findsOneWidget);
  });

  testWidgets('home bell hides when everything is read', (tester) async {
    final session = await _session();
    void nav(String v, {int? docId, int? requestId, String? refNo, String? draftId}) {}
    final ResidentNav onNav = nav;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ResidentHome(
            session: session,
            api: _FakeBellApi(unread: 0),
            sync: _sync(),
            onNavigate: onNav),
      ),
    ));
    await _pumps(tester);
    expect(bellDot(), findsNothing);
  });

  testWidgets('requests list bell reflects unread count', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RequestListScreen(
          api: _FakeBellApi(unread: 1),
          sync: _sync(),
          onNavigate: (_, {docId, requestId, refNo, draftId}) {},
        ),
      ),
    ));
    await _pumps(tester);
    expect(bellDot(), findsOneWidget);
  });

  testWidgets('requests list bell hides when everything is read',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RequestListScreen(
          api: _FakeBellApi(unread: 0),
          sync: _sync(),
          onNavigate: (_, {docId, requestId, refNo, draftId}) {},
        ),
      ),
    ));
    await _pumps(tester);
    expect(bellDot(), findsNothing);
  });

  testWidgets('home bell lights up when mail arrives (5s poll)',
      (tester) async {
    final session = await _session();
    final api = _FakeBellApi(unread: 0);
    void nav(String v, {int? docId, int? requestId, String? refNo, String? draftId}) {}
    final ResidentNav onNav = nav;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body:
            ResidentHome(session: session, api: api, sync: _sync(), onNavigate: onNav),
      ),
    ));
    await _pumps(tester);
    expect(bellDot(), findsNothing);

    api.unread = 3;
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(bellDot(), findsOneWidget);
  });

  testWidgets('list bell refreshes when app resumes from background',
      (tester) async {
    final api = _FakeBellApi(unread: 0);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RequestListScreen(
          api: api,
          sync: _sync(),
          onNavigate: (_, {docId, requestId, refNo, draftId}) {},
        ),
      ),
    ));
    await _pumps(tester);
    expect(bellDot(), findsNothing);

    api.unread = 1;
    tester.binding
        .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(bellDot(), findsOneWidget);
  });

  testWidgets('bell clears after reading everything (poll sees zero)',
      (tester) async {
    final api = _FakeBellApi(unread: 2);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: RequestListScreen(
          api: api,
          sync: _sync(),
          onNavigate: (_, {docId, requestId, refNo, draftId}) {},
        ),
      ),
    ));
    await _pumps(tester);
    expect(bellDot(), findsOneWidget);

    api.unread = 0;
    await tester.pump(const Duration(seconds: 6));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(bellDot(), findsNothing);
  });
}
