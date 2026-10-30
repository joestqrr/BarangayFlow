// UI phase 10 step 3: one sentence per empty situation, on both surfaces.
//
// The same moment used to speak in four voices. A filtered miss was
// "No requests match this filter." on the resident list but "No residents
// match this search." on the staff roster (with no way out of the search at
// all); an empty list was "No requests yet. Start one from Home.", "Queue is
// clear. Nice work.", "No audit entries yet." and "Nothing here right now.";
// an empty page was "Nothing on this page." only on one of the two lists.
//
// EmptyCopy (lib/widgets/async_widgets.dart) is now the single source. This
// test walks the three situations and asserts the sentence *and* that the
// filtered miss carries the way out of the filter (phase 9's rule: never a
// dead end).
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_lists.dart';
import 'package:barangay_flow/screens/staff/staff_manage.dart';
import 'package:barangay_flow/screens/staff/staff_pages.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:barangay_flow/widgets/async_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _request(int id) => {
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

/// Serves an empty list, a search that misses, or a longer list with an empty
/// second page — the three situations, driven by one flag each.
class _CopyApi extends ApiClient {
  _CopyApi({this.rows = 0, this.pages = 1, this.residents = 0})
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  /// Rows on page 1 of the requests list.
  final int rows;
  final int pages;
  final int residents;

  Map<String, dynamic> _page(List<Map<String, dynamic>> items, int page) => {
        'success': true,
        'data': {
          'items': items,
          'total': rows,
          'page': page,
          'per_page': 10,
          'pages': pages,
        },
      };

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/requests') {
      final page = int.parse(query?['page'] ?? '1');
      if ((query?['search'] ?? '').isNotEmpty) {
        return _page(const [], 1); // a search that matches nothing
      }
      if ((query?['status'] ?? '') != '' &&
          query!['status'] != 'Submitted') {
        return _page(const [], 1); // a status filter that matches nothing
      }
      if (page > 1) return _page(const [], page);
      return _page([for (var i = 0; i < rows; i++) _request(i + 1)], page);
    }
    if (path == '/api/document-types') {
      return {
        'success': true,
        'data': [
          {'id': 1, 'name': 'Barangay Clearance'},
        ],
      };
    }
    if (path == '/api/staff/residents') {
      final search = (query?['search'] ?? '').trim();
      final items = search.isNotEmpty
          ? const <Map<String, dynamic>>[]
          : [
              for (var i = 0; i < residents; i++)
                {
                  'id': i + 1,
                  'email': 'r$i@example.com',
                  'role': 'resident',
                  'full_name': 'Resident ${i + 1}',
                  'contact_number': '09467652023',
                  'address': 'Doña Rosario',
                  'created_at': '2026-01-05T08:00:00',
                }
            ];
      return {
        'success': true,
        'data': {
          'items': items,
          'total': items.length,
          'page': 1,
          'per_page': 10,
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

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _pumpResidentList(WidgetTester tester, _CopyApi api,
    {Size size = const Size(500, 2000), double textScale = 1.0}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTokens.theme(),
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: RequestListScreen(
            api: api,
            sync: OfflineSync(session: AuthSession(api: api)),
            onNavigate: (_, {docId, requestId, refNo, draftId}) {},
          ),
        ),
      ),
    ),
  ));
  await _settle(tester);
}

Future<void> _pumpStaffQueue(WidgetTester tester, _CopyApi api,
    {Size size = const Size(1280, 900), double textScale = 1.0}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTokens.theme(),
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: Scaffold(
          body: StaffRequestsPage(
            api: api,
            onNavigate: (_, {requestId, residentId}) {},
          ),
        ),
      ),
    ),
  ));
  await _settle(tester);
}

Future<void> _pumpResidents(WidgetTester tester, _CopyApi api) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTokens.theme(),
    home: Scaffold(
      body: ResidentsPage(
        api: api,
        onNavigate: (_, {requestId, residentId}) {},
      ),
    ),
  ));
  await _settle(tester);
}

/// The wordings this pass retired. None of them may come back: two screens
/// saying different things about the same situation is the bug.
const _retired = [
  'No requests match this filter.',
  'No requests yet. Start one from Home.',
  'No residents match this search.',
  'Nothing here right now.',
  'Queue is clear. Nice work.',
  'No audit entries yet.',
  'No notifications yet.',
  'No document types yet. Create one to get started.',
  'No document types published yet.',
  'You’re all caught up. New request activity will appear here.',
];

void _expectNoRetiredWording() {
  for (final old in _retired) {
    expect(find.text(old), findsNothing,
        reason: 'retired wording came back: "$old"');
  }
}

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    clearApiCache();
  });

  testWidgets('the three empty situations speak one sentence on both surfaces',
      (tester) async {
    // 1. Genuinely empty: nothing has been created yet, so offer the action
    //    that starts the task.
    await _pumpResidentList(tester, _CopyApi(rows: 0));
    expect(find.text(EmptyCopy.nothingYet), findsOneWidget);
    expect(find.text('Request your first document'), findsOneWidget);
    _expectNoRetiredWording();
    await _dispose(tester);

    // 2. Filtered miss: the sentence plus the way out of the filter, and the
    //    way out actually works.
    clearApiCache();
    await _pumpResidentList(tester, _CopyApi(rows: 3));
    await tester.enterText(find.byType(TextField).first, 'nope');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await _settle(tester);
    expect(find.text(EmptyCopy.noMatch), findsOneWidget);
    expect(find.text(EmptyCopy.clearSearchAndFilters), findsOneWidget);
    _expectNoRetiredWording();
    await tester.tap(find.text(EmptyCopy.clearSearchAndFilters));
    await _settle(tester);
    expect(find.text(EmptyCopy.noMatch), findsNothing);
    expect(find.text('BF-2026-00001'), findsOneWidget);
    await _dispose(tester);

    // 3. Empty page of an otherwise non-empty list: still offers a way back.
    clearApiCache();
    await _pumpResidentList(tester, _CopyApi(rows: 1, pages: 3));
    await tester.tap(find.byTooltip('Next page'));
    await _settle(tester);
    expect(find.text(EmptyCopy.emptyPage), findsOneWidget);
    expect(find.text('Back to first page'), findsOneWidget);
    _expectNoRetiredWording();
    await _dispose(tester);

    // ...and the staff side of the same two list situations.
    clearApiCache();
    await _pumpStaffQueue(tester, _CopyApi(rows: 0));
    expect(find.text(EmptyCopy.nothingYet), findsOneWidget);
    _expectNoRetiredWording();
    await _dispose(tester);

    clearApiCache();
    await _pumpResidents(tester, _CopyApi(residents: 2));
    await tester.enterText(find.byType(TextField).first, 'nobody');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await _settle(tester);
    expect(find.text(EmptyCopy.noMatch), findsOneWidget);
    // The roster has a search but no filters, so the recovery names the one
    // control it owns — and it did not exist before this pass: backspacing was
    // the only way out of a search that matched nobody.
    expect(find.text(EmptyCopy.clearSearch), findsOneWidget);
    _expectNoRetiredWording();
    await tester.tap(find.text(EmptyCopy.clearSearch));
    await _settle(tester);
    expect(find.text(EmptyCopy.noMatch), findsNothing);
    expect(find.text('Resident 1'), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets('the new sentences fit the narrowest phone and the staff console',
      (tester) async {
    // The longest sentence, on a 390px phone with XL text: it has to wrap
    // inside the empty state, not overflow it.
    await _pumpResidentList(tester, _CopyApi(rows: 3),
        size: const Size(390, 844), textScale: 1.3);
    await tester.enterText(find.byType(TextField).first, 'nope');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await _settle(tester);
    expect(find.text(EmptyCopy.noMatch), findsOneWidget);
    expect(tester.takeException(), isNull,
        reason: 'the longest sentence must wrap at 390px / 1.3x');
    await _dispose(tester);

    // The shortest, same phone.
    clearApiCache();
    await _pumpResidentList(tester, _CopyApi(rows: 0),
        size: const Size(390, 844), textScale: 1.3);
    expect(find.text(EmptyCopy.nothingYet), findsOneWidget);
    expect(tester.takeException(), isNull,
        reason: 'the shortest sentence must fit at 390px / 1.3x');
    await _dispose(tester);

    // Both sentences on the staff console, where the empty state sits inside
    // a panel rather than a full page.
    clearApiCache();
    await _pumpStaffQueue(tester, _CopyApi(rows: 0));
    expect(find.text(EmptyCopy.nothingYet), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _dispose(tester);

    clearApiCache();
    await _pumpStaffQueue(tester, _CopyApi(rows: 1));
    await tester.tap(find.text('Processing'));
    await _settle(tester);
    expect(find.text(EmptyCopy.noMatch), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _dispose(tester);
  });

  testWidgets('the staff queue filtered miss carries the way out',
      (tester) async {
    await _pumpStaffQueue(tester, _CopyApi(rows: 1));
    expect(find.text('BF-2026-00001'), findsOneWidget);

    // A status chip that matches nothing: the sentence must be the same one
    // the resident list uses, and the clear action must be offered.
    await tester.tap(find.text('Processing'));
    await _settle(tester);
    expect(find.text(EmptyCopy.noMatch), findsOneWidget);
    expect(find.text(EmptyCopy.clearSearchAndFilters), findsOneWidget);

    await tester.tap(find.text(EmptyCopy.clearSearchAndFilters));
    await _settle(tester);
    expect(find.text('BF-2026-00001'), findsOneWidget);
    await _dispose(tester);
  });
}