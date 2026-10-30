// The resident form's three ways to get stuck: a banner that lies, an error you
// cannot see, and a date picker that refuses to open.
//
//   - the summary banner ("Please complete the highlighted fields") was only
//     cleared by the next validation pass, so it stayed on screen claiming
//     problems after the resident had fixed every one of them;
//   - validation flagged fields but never scrolled to them; on a long form the
//     offending question was usually off-screen above or below the fold and the
//     only feedback was the banner next to the button;
//   - the date picker fed whatever was typed straight into `initialDate`, so a
//     typed 1899-06-01 (or 2099-01-01) tripped showDatePicker's range assertion
//     instead of opening.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _field(String key, String label,
        {String type = 'text', bool required = true}) =>
    {'key': key, 'type': type, 'label': label, 'required': required};

Map<String, dynamic> _doc(List<Map<String, dynamic>> fields) => {
      'id': 7,
      'name': 'Barangay Clearance',
      'description': 'Proof of residency for work or school.',
      'fee_note': 'PHP 20',
      'processing_time_note': '1 business day',
      'pickup_note': 'Bring your original ID.',
      'eligibility_note': null,
      'version_number': 1,
      'schema': {'version': 1, 'fields': fields, 'attachments': []},
      'requirements': [],
    };

class _FakeApi extends ApiClient {
  _FakeApi(this.doc)
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  final Map<String, dynamic> doc;

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path.startsWith('/api/document-types/')) {
      return {'success': true, 'data': doc};
    }
    return {'success': true, 'data': []};
  }
}

Future<AuthSession> _session() async {
  SharedPreferences.setMockInitialValues({
    'bf_token': 'test-token',
    'bf_user': jsonEncode({
      'email': 'maria.santos@example.com',
      'role': 'resident',
      'profile': {'full_name': 'Maria Santos'},
    }),
  });
  final session = AuthSession();
  await session.load();
  return session;
}

Future<_FakeApi> _pumpForm(WidgetTester tester,
    {required Map<String, dynamic> doc,
    Size view = const Size(420, 780)}) async {
  tester.view.physicalSize = view;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final api = _FakeApi(doc);
  final session = await _session();
  final sync = OfflineSync(session: session, api: () => api);
  addTearDown(sync.dispose);

  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: RequestFormScreen(
        api: api,
        docId: 7,
        sync: sync,
        onNavigate: (v, {docId, requestId, refNo, draftId}) {},
      ),
    ),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return api;
}

void main() {
  setUp(clearApiCache);

  testWidgets('the summary banner clears as soon as the last error is fixed',
      (tester) async {
    // `purpose` is a schema question (so the legacy free-text field is not
    // rendered) and optional, leaving `full_name` as the only problem.
    await _pumpForm(
        tester,
        doc: _doc([
          _field('full_name', 'Full name'),
          _field('purpose', 'Purpose of request', required: false),
        ]));

    await tester.tap(find.text('Review Request'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Please complete the highlighted fields.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'Maria Santos');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The only highlighted field is fixed, so the banner is now a lie.
    expect(find.text('Please complete the highlighted fields.'), findsNothing);
    expect(find.text('Full name is required.'), findsNothing);
  });

  testWidgets('review scrolls to a problem that is below the fold',
      (tester) async {
    // Only the last question is required (so it is also the first problem) and
    // it starts off-screen.
    final fields = <Map<String, dynamic>>[
      _field('purpose', 'Purpose of request', required: false),
      for (var i = 2; i <= 8; i++)
        _field('extra_$i', 'Extra question $i', required: false),
      _field('last_one', 'Uploader name'),
    ];
    await _pumpForm(tester, doc: _doc(fields), view: const Size(420, 620));

    final lastLabel = find.text('Uploader name *');
    expect(lastLabel, findsOneWidget);
    final before = tester.getRect(lastLabel);
    expect(before.top, greaterThan(620),
        reason: 'the point of the test is that it starts off-screen');

    await tester.tap(find.text('Review Request'));
    await tester.pump();
    // The reveal is a 280ms ensureVisible animation, and its ticker only starts
    // on the frame after the post-frame callback creates it.
    await tester.pumpAndSettle();

    final after = tester.getRect(lastLabel);
    expect(after.bottom, lessThanOrEqualTo(620));
    // And the stale banner/scroll did not fight each other: still on step 0.
    expect(find.text('Review Request'), findsOneWidget);
  });

  testWidgets('a typed out-of-range date opens the picker instead of asserting',
      (tester) async {
    await _pumpForm(
        tester, doc: _doc([_field('birth_date', 'Birth date', type: 'date')]));

    for (final typed in ['1899-06-01', '2099-01-01']) {
      await tester.enterText(find.byType(TextField).first, typed);
      await tester.pump();

      await tester.tap(find.byTooltip('Pick a date'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(tester.takeException(), isNull,
          reason: '$typed is outside 1900..next year');
      expect(find.byType(DatePickerDialog), findsOneWidget,
          reason: '$typed should still open the calendar');

      Navigator.of(tester.element(find.byType(DatePickerDialog))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
  });
}
