// Recovery paths for the resident list + profile dialog (UI phase 9 step 2).
//
// Three dead ends / visual breaks this pins down:
//   - a page that stopped existing left the resident on an empty screen that
//     said "go back a page" while the pager (pages > 1 only) had vanished;
//   - a search that matched nothing could only be undone by pressing Enter on
//     an empty box, because the field applies on submit and had no clear ✕;
//   - the profile dialog overflowed by 36px with the phone keyboard up.
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_lists.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _item(int id) => {
      'id': id,
      'reference_number': 'BF-2026-${id.toString().padLeft(5, '0')}',
      'document_type': 'Barangay Clearance',
      'document_type_id': 1,
      'purpose': 'Testing',
      'request_type': 'Employment',
      'status': 'Submitted',
      'staff_remarks': null,
      'pickup_instructions': null,
      'created_at': '2026-10-16T20:36:00.028880',
      'updated_at': '2026-10-16T20:36:00.028880',
      'attachments': [],
    };

/// Page 1 lists [pageOne] rows across [pages] pages; page 2 comes back empty.
///
/// With [shrink] the server also reports "page 2 of 1" — what happens when the
/// only row on the last page leaves the queue. Without it page 2 is simply an
/// empty page in the middle of a longer list. A non-empty `search` matches
/// nothing.
class _ShrinkingApi extends ApiClient {
  _ShrinkingApi({
    this.pageOne = 1,
    this.pages = 2,
    this.shrink = true,
  }) : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  final int pageOne;
  final int pages;
  final bool shrink;
  final requests = <Map<String, String>>[];

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/requests') {
      final q = <String, String>{...?query};
      requests.add(q);
      final page = int.parse(q['page'] ?? '1');
      final search = (q['search'] ?? '').trim();
      if (search.isNotEmpty) {
        // A search always misses here: the point is the way back out of it.
        final hits = <Map<String, dynamic>>[];
        return {
          'success': true,
          'data': {
            'items': hits,
            'total': hits.length,
            'page': 1,
            'per_page': 10,
            'pages': 1,
          },
        };
      }
      if (page > 1) {
        return {
          'success': true,
          'data': {
            'items': <dynamic>[],
            'total': shrink ? pageOne : pageOne + 20,
            'page': page,
            'per_page': 10,
            // A shrunk list no longer has this page at all.
            'pages': shrink ? 1 : pages,
          },
        };
      }
      return {
        'success': true,
        'data': {
          'items': [for (var i = 0; i < pageOne; i++) _item(i + 1)],
          'total': pageOne,
          'page': 1,
          'per_page': 10,
          'pages': pages,
        },
      };
    }
    if (path == '/api/notifications') {
      return {
        'success': true,
        'data': {'items': <dynamic>[], 'unread_count': 0},
      };
    }
    throw ApiException('not found', 404);
  }
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

Future<void> _pumpList(WidgetTester tester, _ShrinkingApi api) async {
  tester.view.physicalSize = const Size(500, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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
}

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  setUp(clearApiCache);

  group('empty page recovery', () {
    testWidgets('a vanished page 2 falls back to page one instead of a dead end',
        (tester) async {
      final api = _ShrinkingApi(pageOne: 1, pages: 2);
      await _pumpList(tester, api);
      expect(find.text('BF-2026-00001'), findsOneWidget);
      expect(find.text('Page 1 of 2 · 1 total'), findsOneWidget);

      await tester.tap(find.byTooltip('Next page'));
      await _settle(tester);

      // Healed back to page one: rows, live pager, and the dead-end copy is
      // never shown.
      expect(find.text('BF-2026-00001'), findsOneWidget);
      expect(find.text('Nothing on this page.'), findsNothing);
      expect(find.text('Page 1 of 2 · 1 total'), findsOneWidget);
      expect(find.byTooltip('Previous page'), findsOneWidget);

      await _dispose(tester);
    });

    testWidgets('a genuinely empty middle page still offers a way back',
        (tester) async {
      // shrink: false -> page 2 of 3 with no rows, so the healing branch does
      // not apply and the empty state itself has to carry the escape.
      final api = _ShrinkingApi(pageOne: 1, pages: 3, shrink: false);
      await _pumpList(tester, api);
      await tester.tap(find.byTooltip('Next page'));
      await _settle(tester);

      expect(find.text('Nothing on this page.'), findsOneWidget);
      final back = find.text('Back to first page');
      expect(back, findsOneWidget);

      await tester.tap(back);
      await _settle(tester);

      expect(find.text('BF-2026-00001'), findsOneWidget);

      await _dispose(tester);
    });
  });

  group('search recovery', () {
    testWidgets('a filtered miss offers one tap out of the filter',
        (tester) async {
      final api = _ShrinkingApi(pageOne: 3, pages: 1);
      await _pumpList(tester, api);
      expect(find.text('BF-2026-00001'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'nope');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await _settle(tester);

      expect(find.text('No requests match this filter.'), findsOneWidget);
      final clear = find.text('Clear search and filters');
      expect(clear, findsOneWidget);

      await tester.tap(clear);
      await _settle(tester);

      // Back to the full list, with the box emptied.
      expect(find.text('No requests match this filter.'), findsNothing);
      expect(find.text('BF-2026-00001'), findsOneWidget);
      expect(api.requests.last.containsKey('search'), isFalse);

      await _dispose(tester);
    });

    testWidgets('the field grows a clear button that drops the query',
        (tester) async {
      final api = _ShrinkingApi(pageOne: 3, pages: 1);
      await _pumpList(tester, api);

      // Nothing to clear before typing.
      expect(find.bySemanticsLabel('Clear search'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'BF-2026');
      await tester.pump();
      expect(find.bySemanticsLabel('Clear search'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Clear search'));
      await _settle(tester);
      expect(find.bySemanticsLabel('Clear search'), findsNothing);

      await _dispose(tester);
    });

    testWidgets('backspacing an applied search to empty drops it',
        (tester) async {
      final api = _ShrinkingApi(pageOne: 3, pages: 1);
      await _pumpList(tester, api);

      await tester.enterText(find.byType(TextField).first, 'nope');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await _settle(tester);
      expect(find.text('No requests match this filter.'), findsOneWidget);

      // Erase the query by hand — the list must come back without needing a
      // second submit.
      await tester.enterText(find.byType(TextField).first, '');
      await _settle(tester);

      expect(find.text('No requests match this filter.'), findsNothing);
      expect(find.text('BF-2026-00001'), findsOneWidget);

      await _dispose(tester);
    });
  });

  group('profile edit dialog', () {
    testWidgets('fits a phone keyboard without overflowing', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ProfileScreen(
            session: AuthSession(
                api: ApiClient(
                    baseUrl: 'http://localhost:1', tokenReader: () => 't')),
            onNavigate: (_, {docId, requestId, refNo, draftId}) {},
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 400));

      await tester.tap(find.text('Edit profile'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      // Phone keyboard up (~320 logical px) while the resident fills the form.
      tester.view.viewInsets = const FakeViewPadding(bottom: 320);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(tester.takeException(), isNull,
          reason: 'the dialog content must scroll, not overflow');

      // The last field and the actions are reachable (scrollable: true).
      expect(find.text('Birthdate (YYYY-MM-DD, optional)'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);

      tester.view.resetViewInsets();
      await tester.pump();
    });
  });
}
