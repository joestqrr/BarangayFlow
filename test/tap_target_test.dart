// UI phase 10 step 2: every control a finger is meant to hit is at least
// 44×44 (AppTokens.minTapTarget).
//
// An audit of every tappable in both surfaces found four real offenders, all
// measured here at the viewport where they were measured failing:
//   - the staff queue's clear-search ✕ was 38×38 (an 18px glyph in 10px of
//     padding) sitting 2px from the search box;
//   - the shared search field's ✕ was 32×42 — the field it lives in was only
//     42 tall, so it could not hold a 44px target;
//   - brand buttons (FlowButton) were 42 tall and text links (FigmaTextButton)
//     42–43, so every primary action in the app was under the floor;
//   - the staff queue's document-type filter was 40 tall, the shortest thing
//     in its toolbar.
//
// Left alone on purpose: Material's own TextButton / IconButton / Chip /
// Checkbox, whose tap target the framework already pads to 48 (their painted
// box is smaller than the area that responds to a finger), `_IconBtn` at 44,
// the staff header back button at 44, and the consent checkbox — that one sits
// inside a full-width row that is itself the target.
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_lists.dart';
import 'package:barangay_flow/screens/staff/staff_pages.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:barangay_flow/widgets/common.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _item(int id) => {
      'id': id,
      'reference_number': 'BF-2026-0000$id',
      'document_type': 'Barangay Clearance',
      'document_type_id': 1,
      'purpose': 'Testing',
      'request_type': 'Employment',
      'status': 'Submitted',
      'staff_remarks': null,
      'pickup_instructions': null,
      'created_at': '2026-10-16T20:36:00',
      'updated_at': '2026-10-16T20:36:00',
      'resident_user_id': 10,
      'attachments': [],
      'resident': {
        'id': 10,
        'email': 'r@example.com',
        'full_name': 'Resident Ten',
      },
    };

class _QueueApi extends ApiClient {
  _QueueApi() : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/document-types') {
      return {
        'success': true,
        'data': [
          {'id': 1, 'name': 'Barangay Clearance'},
        ],
      };
    }
    if (path == '/api/requests') {
      // A search that matches nothing still has to leave the ✕ reachable.
      final search = query?['search'];
      final rows = search == null ? [_item(1)] : <Map<String, dynamic>>[];
      return {
        'success': true,
        'data': {
          'items': rows,
          'page': 1,
          'per_page': 10,
          'total': rows.length,
          'pages': 1,
        },
      };
    }
    if (path == '/api/notifications') {
      return {
        'success': true,
        'data': {'items': <Map<String, dynamic>>[], 'unread_count': 0},
      };
    }
    return {'success': true, 'data': <String, dynamic>{}};
  }
}

/// The ✕ the screens draw for "clear the search" — labelled, never a bare
/// glyph, which is why it can be found at all.
Finder _clearSearch() => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'Clear search');

/// Nothing matched means nothing was measured — a failure, not a pass.
void _expectAtLeastTapTarget(WidgetTester tester, Finder finder,
    {required String what}) {
  final count = finder.evaluate().length;
  expect(count, greaterThan(0), reason: 'no $what found to measure');
  for (var i = 0; i < count; i++) {
    final size = tester.getSize(finder.at(i));
    expect(
      size.width >= AppTokens.minTapTarget &&
          size.height >= AppTokens.minTapTarget,
      isTrue,
      reason: '$what #${i + 1} is ${size.width}×${size.height}, under the '
          '${AppTokens.minTapTarget}px touch floor',
    );
  }
}

Future<void> _pumpStaffQueue(WidgetTester tester) async {
  // The staff console's real width — the toolbar only gets tight here.
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTokens.theme(),
    home: Scaffold(
      body: StaffRequestsPage(
        api: _QueueApi(),
        onNavigate: (_, {requestId, residentId}) {},
      ),
    ),
  ));
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _pumpResidentList(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final session =
      AuthSession(api: ApiClient(baseUrl: 'http://localhost:1', tokenReader: () => 't'));
  await tester.pumpWidget(MaterialApp(
    theme: AppTokens.theme(),
    home: Scaffold(
      body: RequestListScreen(
        api: _QueueApi(),
        sync: OfflineSync(session: session),
        onNavigate: (_, {docId, requestId, refNo, draftId}) {},
      ),
    ),
  ));
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    clearApiCache();
  });

  testWidgets('the staff queue clear-search buttons are finger-sized',
      (tester) async {
    await _pumpStaffQueue(tester);
    await tester.enterText(find.byType(TextField).first, 'nothing');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    // The queue has two of them: the one inside the search field and the
    // toolbar's own. Both used to be under 44 (32×42 and 38×38).
    expect(_clearSearch(), findsWidgets);
    _expectAtLeastTapTarget(tester, _clearSearch(), what: 'clear-search ✕');
  });

  testWidgets('the resident search field clear button is finger-sized',
      (tester) async {
    await _pumpResidentList(tester);
    await tester.enterText(find.byType(TextField).first, 'nothing');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(_clearSearch(), findsOneWidget);
    _expectAtLeastTapTarget(tester, _clearSearch(), what: 'search ✕');
  });

  testWidgets('the staff document-type filter is finger-sized',
      (tester) async {
    await _pumpStaffQueue(tester);

    final filter = find.byTooltip('Filter by document type');
    expect(filter, findsOneWidget);
    _expectAtLeastTapTarget(tester, filter, what: 'document-type filter');
  });

  testWidgets('brand buttons and text links are finger-sized', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTokens.theme(),
      home: Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FlowButton(label: 'Sign in', onTap: () {}),
              FigmaTextButton(label: 'View all', onTap: () {}),
            ],
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    _expectAtLeastTapTarget(tester, find.byType(FlowButton), what: 'FlowButton');
    _expectAtLeastTapTarget(
        tester, find.byType(FigmaTextButton), what: 'FigmaTextButton');
  });
}