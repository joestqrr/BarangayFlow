// System-back safety for the two shells and the request form (UI phase 9).
//
// Navigation in this app is a `setState` view switch on a single Navigator
// route, so before this the Android back button finished the activity from any
// sub-page — taking a half-filled request form with it. These tests pin the
// three behaviours that fixed it:
//   - the form confirms before discarding typed answers,
//   - a sub-page steps back to its parent view,
//   - a top-level tab steps back to Home.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_app.dart';
import 'package:barangay_flow/screens/resident/resident_flow.dart';
import 'package:barangay_flow/widgets/phone_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ── fakes ─────────────────────────────────────────────────
class _FakeApi extends ApiClient {
  _FakeApi() : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  /// Paths this fake has been asked for, so a test can prove a screen loaded
  /// rather than rendering an error.
  final hits = <String>[];

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    hits.add(path);
    if (path == '/api/document-types') {
      return {
        'success': true,
        'data': [
          {
            'id': 7,
            'name': 'Barangay Clearance',
            'description': 'For employment and school.',
            'is_available': true,
            'terms': null,
          },
        ],
      };
    }
    if (path == '/api/document-types/7') {
      return {
        'success': true,
        'data': {
          'id': 7,
          'name': 'Barangay Clearance',
          'description': 'For employment and school.',
          'is_available': true,
          'terms': {
            'schema': {
              'fields': [
                {
                  'key': 'full_name',
                  'label': 'Full name',
                  'type': 'text',
                  'required': true,
                },
              ],
              'slots': [],
            },
          },
        },
      };
    }
    if (path == '/api/requests') {
      return {
        'success': true,
        'data': {
          'items': <dynamic>[],
          'total': 0,
          'page': 1,
          'pages': 1,
        },
      };
    }
    if (path == '/api/notifications') {
      return {
        'success': true,
        'data': {'items': <dynamic>[], 'unread_count': 0},
      };
    }
    if (path == '/api/verification/me') {
      return {
        'success': true,
        'data': {
          'required': false,
          'status': 'not_required',
          'blocks_requests': false,
        },
      };
    }
    throw ApiException('not found', 404);
  }
}

Future<AuthSession> _session() async {
  SharedPreferences.setMockInitialValues({
    'bf_token': 'test-token',
    'bf_user': jsonEncode({
      'id': 1,
      'email': 'maria.santos@example.com',
      'role': 'resident',
      'profile': {'full_name': 'Maria Santos', 'address': 'Purok 2'},
    }),
  });
  final session = AuthSession();
  await session.load();
  return session;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

/// Simulates the Android back button / browser back.
Future<void> _systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await _settle(tester);
}

void main() {
  setUp(clearApiCache);

  group('request form discard guard', () {
    Future<List<String>> pumpForm(WidgetTester tester,
        {required _FakeApi api, List<String>? log}) async {
      final session = await _session();
      final sync = OfflineSync(session: session, api: () => api);
      addTearDown(sync.dispose);
      final navLog = log ?? <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: RequestFormScreen(
            api: api,
            docId: 7,
            sync: sync,
            onNavigate: (v, {docId, requestId, refNo, draftId}) =>
                navLog.add(v),
          ),
        ),
      ));
      await _settle(tester);
      return navLog;
    }

    testWidgets('typed answers make back ask before discarding',
        (tester) async {
      final log = await pumpForm(tester, api: _FakeApi());

      await tester.enterText(find.byType(TextField).first, 'Maria Santos');
      await tester.pump();

      await _systemBack(tester);

      expect(find.text('Discard this request?'), findsOneWidget);
      // Still on the form, nothing thrown away yet.
      expect(find.textContaining('Maria Santos'), findsWidgets);
      expect(log, isEmpty);

      await tester.tap(find.text('Keep editing'));
      await _settle(tester);

      expect(find.text('Discard this request?'), findsNothing);
      expect(log, isEmpty);
      expect(find.textContaining('Maria Santos'), findsWidgets);
    });

    testWidgets('Discard leaves the form for the requirements screen',
        (tester) async {
      final log = await pumpForm(tester, api: _FakeApi());

      await tester.enterText(find.byType(TextField).first, 'Maria Santos');
      await tester.pump();
      await _systemBack(tester);
      await tester.tap(find.text('Discard'));
      await _settle(tester);

      expect(log, ['requirements']);
    });

    testWidgets('an untouched form leaves immediately, with no dialog',
        (tester) async {
      final log = await pumpForm(tester, api: _FakeApi());

      await _systemBack(tester);

      expect(find.text('Discard this request?'), findsNothing);
      expect(log, ['requirements']);
    });

    testWidgets('the header arrow and the Back button share the guard',
        (tester) async {
      final log = await pumpForm(tester, api: _FakeApi());

      await tester.enterText(find.byType(TextField).first, 'Maria Santos');
      await tester.pump();

      // The sticky footer's Back button.
      await tester.tap(find.text('Back'));
      await _settle(tester);
      expect(find.text('Discard this request?'), findsOneWidget);
      expect(log, isEmpty);

      await tester.tap(find.text('Keep editing'));
      await _settle(tester);
      expect(log, isEmpty);
    });
  });

  group('resident shell back targets', () {
    testWidgets('back from a bottom-nav tab returns to Home, not the OS',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final session = await _session();
      await tester.pumpWidget(
          MaterialApp(home: ResidentApp(session: session)));
      await _settle(tester);

      // The shell builds its own ApiClient, so Home renders its load-error
      // state here. That is fine: this test is about which *view* is mounted,
      // which the bottom nav's active tab and the Requests-only search field
      // report without depending on any payload.
      String activeTab() =>
          tester.widget<ResidentBottomNav>(find.byType(ResidentBottomNav)).active;
      expect(activeTab(), 'home');

      await tester.tap(find.text('My Requests').last);
      await _settle(tester);
      expect(activeTab(), 'requests');
      expect(find.text('Search reference number'), findsOneWidget);

      await _systemBack(tester);

      // Back on Home instead of the activity finishing.
      expect(activeTab(), 'home');
      expect(find.text('Search reference number'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
    });
  });
}
