// Resident Home is a fixed, fit-to-screen layout: it must NOT scroll on a
// normal phone, and it must not overflow on short or wide viewports.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_home.dart';
import 'package:barangay_flow/widgets/phone_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHomeApi extends ApiClient {
  _FakeHomeApi() : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/document-types') {
      return {
        'success': true,
        'data': [
          {'id': 1, 'name': 'Barangay Clearance', 'description': 'desc'},
          {'id': 2, 'name': 'Certificate of Residency', 'description': 'desc'},
        ],
      };
    }
    if (path == '/api/requests') {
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
            {
              'id': 2,
              'reference_number': 'BR-2026-0002',
              'document_type': 'Certificate of Residency',
              'status': 'Processing',
              'created_at': '2026-10-02T09:00:00',
            },
            {
              'id': 3,
              'reference_number': 'BR-2026-0003',
              'document_type': 'Barangay Clearance',
              'status': 'Ready for Pickup',
              'created_at': '2026-10-03T09:00:00',
            },
          ],
          'total': 3,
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

Future<void> _pumpHome(WidgetTester tester) async {
  final session = await _session();
  void nav(String v, {int? docId, int? requestId, String? refNo, String? draftId}) {}
  await tester.pumpWidget(MaterialApp(
    home: PhoneShell(
      bottomNav: ResidentBottomNav(active: 'home', onNavigate: (_) {}),
      child: ResidentHome(
          session: session,
          api: _FakeHomeApi(),
          sync: OfflineSync(session: session),
          onNavigate: nav),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUp(clearApiCache);

  testWidgets('home fits a standard phone without scrolling', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpHome(tester);

    // A fixed layout owns the whole viewport — no scroll view in the body.
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home stays fixed on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpHome(tester);

    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home is responsive on a wide desktop window', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpHome(tester);

    // Capped + centered: the shell never lets the mobile UI stretch across
    // the whole desktop window.
    final body = tester.getSize(find.byType(ResidentHome));
    expect(body.width, lessThanOrEqualTo(520));
    expect(tester.takeException(), isNull);
  });
}
