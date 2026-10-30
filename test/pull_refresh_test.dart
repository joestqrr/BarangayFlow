// Pull-to-refresh on Home: same indicator and same contract as My Requests —
// Material's branded indicator, a loud reload, and a pull that actually asks
// the server instead of being answered from the page cache.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_home.dart';
import 'package:barangay_flow/widgets/figma_motion.dart';
import 'package:barangay_flow/widgets/phone_shell.dart';
import 'package:barangay_flow/widgets/pull_refresh.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Every read is slow enough that the refresh is observably in flight.
class _SlowApi extends ApiClient {
  _SlowApi() : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  static const delay = Duration(milliseconds: 300);
  int requestCalls = 0;

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/document-types') {
      return {
        'success': true,
        'data': [
          {'id': 1, 'name': 'Barangay Clearance', 'description': 'desc'},
        ],
      };
    }
    if (path == '/api/requests') {
      requestCalls++;
      await Future<void>.delayed(delay);
      return {
        'success': true,
        'data': {
          'items': [
            {
              'id': 1,
              'reference_number': 'BR-2026-0001',
              'document_type': 'Barangay Clearance',
              'status': 'Submitted',
              'created_at': '2026-10-01T09:00:00',
            },
          ],
          'total': 1,
          'page': 1,
          'per_page': 5,
          'pages': 1,
        },
      };
    }
    if (path == '/api/notifications') {
      return {
        'success': true,
        'data': {'items': [], 'unread_count': 0},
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

Future<_SlowApi> _pumpHome(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final session = await _session();
  final api = _SlowApi();
  void nav(String v, {int? docId, int? requestId, String? refNo, String? draftId}) {}
  await tester.pumpWidget(MaterialApp(
    home: PhoneShell(
      bottomNav: ResidentBottomNav(active: 'home', onNavigate: (_) {}),
      child: ResidentHome(
          session: session, api: api, sync: OfflineSync(session: session), onNavigate: nav),
    ),
  ));
  // Land the first load so the body is in its fixed (non-scrolling) state.
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
  return api;
}

void main() {
  setUp(clearApiCache);

  testWidgets('home uses the same indicator as My Requests', (tester) async {
    await _pumpHome(tester);

    // Material's RefreshIndicator, brand-tinted — not a bespoke ring.
    expect(find.byType(BrandRefreshIndicator), findsOneWidget);
    expect(find.byType(RefreshIndicator), findsOneWidget);
  });

  testWidgets('pull reloads loudly and hits the API', (tester) async {
    final api = await _pumpHome(tester);
    final before = api.requestCalls;
    expect(find.byType(ShimmerCard), findsNothing);

    // The body has no scroll extent, so this drag is pure overscroll — which
    // is exactly what the indicator listens for. Material damps the pull and
    // only arms at ~25% of the viewport, hence the long drag.
    await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, 600));
    // The indicator snaps into place (150ms) before it calls onRefresh, so
    // the reload only starts a frame after that snap finishes.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump();

    expect(find.byType(ShimmerCard), findsWidgets,
        reason: 'a pull is the loud reload, same as My Requests');
    expect(api.requestCalls, greaterThan(before),
        reason: 'a pull must bust the page cache and hit the API');

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(ShimmerCard), findsNothing);

    // Drain the live poll's in-flight request (it fires at 2s) so no timer
    // outlives the widget tree at teardown.
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);
  });
}
