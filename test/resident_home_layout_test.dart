// Resident Home is a fixed, fit-to-screen layout: it must NOT scroll on a
// normal phone, and it must not overflow on short or wide viewports.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_home.dart';
import 'package:barangay_flow/widgets/figma_motion.dart';
import 'package:barangay_flow/widgets/phone_shell.dart';
import 'package:barangay_flow/widgets/async_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHomeApi extends ApiClient {
  /// Lets individual tests poison a card with the longest status label —
  /// the chip's real worst case for the 320px no-overflow guarantee.
  String recentStatus = 'Submitted';

  /// First-run resident: no saved requests, so Home renders the tall
  /// empty-state card instead of rows.
  bool noRequests = false;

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
          'items': noRequests
              ? []
              : [
                  {
                    'id': 1,
                    'reference_number': 'BR-2026-0001',
                    'document_type': 'Barangay Clearance',
                    'status': recentStatus,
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

Future<void> _pumpHome(
  WidgetTester tester, {
  _FakeHomeApi? api,
  double textScale = 1.0,
}) async {
  final session = await _session();
  void nav(String v, {int? docId, int? requestId, String? refNo, String? draftId}) {}
  await tester.pumpWidget(MaterialApp(
    // The resident's own text-size step, applied the same way AppSettings
    // does it (a scaler above the whole shell).
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: PhoneShell(
      bottomNav: ResidentBottomNav(active: 'home', onNavigate: (_) {}),
      child: ResidentHome(
          session: session,
          api: api ?? _FakeHomeApi(),
          sync: OfflineSync(session: session),
          onNavigate: nav),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

/// Home now carries a pull-to-refresh viewport, so "does not scroll" is no
/// longer "has no scroll view" — it is "the scroll view has nothing to
/// scroll". The body is pinned to the viewport height, so maxScrollExtent
/// must stay 0 on a normal phone.
void _expectNothingToScroll(WidgetTester tester) {
  final scrollable = find.descendant(
    of: find.byType(SingleChildScrollView),
    matching: find.byType(Scrollable),
  );
  expect(scrollable, findsOneWidget);
  expect(tester.state<ScrollableState>(scrollable).position.maxScrollExtent, 0,
      reason: 'the body fits the viewport — nothing may scroll');
}

void main() {
  setUp(clearApiCache);

  testWidgets('home fits a standard phone without scrolling', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpHome(tester);

    // A fixed layout owns the whole viewport — nothing to scroll.
    _expectNothingToScroll(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home stays fixed on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpHome(tester);

    _expectNothingToScroll(tester);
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

  testWidgets('recent card survives the longest status chip at 320px',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // "Waiting for internet" is the longest label ApiStatusChip can render
    // here (server statuses and draft states included). The chip is
    // deliberately inflexible so it hugs the card's right edge on wide
    // screens — this test pins that the smallest card still fits it.
    final api = _FakeHomeApi()..recentStatus = 'Waiting for internet';
    await _pumpHome(tester, api: api);

    expect(find.text('Waiting for internet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('small text shrinks the hero artwork instead of slicing it',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // The hero's height is a *type* budget, so at Small it is shorter than
    // the artwork's 105x108 design block. The artwork used to be laid out at
    // its full size and then cut off by the card's ClipRRect — the top of the
    // orbit ring and both documents disappeared.
    await _pumpHome(tester, textScale: 0.90);

    expect(find.byType(HeroVisual), findsOneWidget);
    // The design box keeps its full size and the box around it is what
    // shrinks: the artwork is scaled, not re-laid-out or clipped.
    expect(
      tester.getSize(find.byKey(const ValueKey('hero-art'))),
      const Size(HeroVisual.designWidth, HeroVisual.designHeight),
    );
    final box = tester.getSize(find.byType(HeroVisual));
    expect(box.height, lessThan(HeroVisual.designHeight),
        reason: 'the compact hero has less room than the artwork needs');
    expect(box.height, greaterThan(HeroVisual.designHeight * 0.75),
        reason: 'and only a little less — it should not shrink to a stub');
    // The scale is uniform, so the artwork cannot squash.
    expect(box.width / box.height,
        closeTo(HeroVisual.designWidth / HeroVisual.designHeight, 0.001));
    expect(tester.takeException(), isNull);
  });

  testWidgets('first-run empty card fits at every text size', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // The empty-state card cannot compress, so its budget has to be an upper
    // bound. It was 31px short at 1.0x — a first-run resident got an
    // overflowing card (stripes in debug, clipped text in release).
    for (final scale in [0.90, 1.00, 1.15, 1.30]) {
      clearApiCache();
      await _pumpHome(tester, api: _FakeHomeApi()..noRequests = true,
          textScale: scale);
      expect(find.text(EmptyCopy.nothingYet), findsOneWidget);
      expect(tester.takeException(), isNull, reason: 'no overflow at $scale');
      // Up to Large it must still land on one screen; XL is allowed to fall
      // back to scrolling rather than clip.
      if (scale <= 1.15) _expectNothingToScroll(tester);
    }
  });
}
