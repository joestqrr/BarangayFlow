// Phase B: the resident form and checklist are driven by the published
// schema, and the answers travel to the server as `form_data`.
//
// The backend re-validates everything (tests/test_dynamic_requests.py); these
// tests only prove the client renders and sends what the schema asked for.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/document_schema.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/offline/request_draft.dart';
import 'package:barangay_flow/screens/resident/resident_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A published catalogue entry, exactly like `GET /api/document-types/{id}`.
Map<String, dynamic> clearanceDoc() => {
      'id': 7,
      'name': 'Barangay Clearance',
      'description': 'Proof of residency for work or school.',
      'fee_note': 'PHP 20',
      'processing_time_note': '1 business day',
      'pickup_note': 'Bring your original ID.',
      'eligibility_note': 'Residents of at least 6 months.',
      'version_number': 2,
      'schema': {
        'version': 1,
        'fields': [
          {
            'key': 'purpose',
            'type': 'select',
            'label': 'Purpose',
            'required': true,
            'options': ['Employment', 'Scholarship'],
          },
          {
            'key': 'full_name',
            'type': 'text',
            'label': 'Full name',
            'required': true,
            'max_length': 80,
          },
          {
            'key': 'information_is_true',
            'type': 'checkbox',
            'label': 'I certify this is true',
            'required': true,
          },
        ],
        'attachments': [
          {
            'key': 'valid_id',
            'label': 'Valid ID',
            'required': true,
            'max_mb': 2,
            'accept': ['png', 'pdf'],
          },
          {
            'key': 'proof_of_residency',
            'label': 'Proof of residency',
            'required': false,
            'max_mb': 5,
            'accept': ['jpg', 'jpeg', 'png', 'pdf'],
          },
        ],
      },
      'requirements': [
        {
          'key': 'valid_id',
          'label': 'Valid ID',
          'detail': null,
          'is_required': true,
          'accept': ['png', 'pdf'],
          'max_mb': 2,
        },
        {
          'key': 'proof_of_residency',
          'label': 'Proof of residency',
          'detail': null,
          'is_required': false,
          'accept': ['jpg', 'jpeg', 'png', 'pdf'],
          'max_mb': 5,
        },
      ],
    };

class _FakeApi extends ApiClient {
  _FakeApi(this.doc, {this.postError})
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  final Map<String, dynamic> doc;
  final ApiException? postError;
  final List<Map<String, dynamic>> posted = [];

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path.startsWith('/api/document-types/')) {
      return {'success': true, 'data': doc};
    }
    return {'success': true, 'data': []};
  }

  @override
  Future<dynamic> post(String path, [Map<String, dynamic>? data]) async {
    if (path == '/api/requests') {
      final err = postError;
      if (err != null) throw err;
      posted.add(Map<String, dynamic>.from(data ?? {}));
      return {
        'success': true,
        'data': {'id': 42, 'reference_number': 'POB9-2026-000042'},
      };
    }
    return {'success': true, 'data': {}};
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

Widget _app(Widget child) => MaterialApp(
      home: Scaffold(body: child),
    );

void main() {
  setUp(clearApiCache);

  testWidgets('the schema decides which questions the form asks',
      (tester) async {
    await tester.pumpWidget(_app(RequirementsScreen(
      api: _FakeApi(clearanceDoc()),
      docId: 7,
      onNavigate: (v, {docId, requestId, refNo, draftId}) {},
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The checklist is the schema's slots, with their own policy.
    expect(find.text('Valid ID'), findsOneWidget);
    expect(find.text('Proof of residency'), findsOneWidget);
    expect(find.text('Required · PNG, PDF · up to 2 MB'), findsOneWidget);
    expect(find.text('Optional · JPG, PNG, PDF · up to 5 MB'), findsOneWidget);
    expect(find.textContaining('Required'), findsWidgets);
    expect(find.textContaining('Optional'), findsOneWidget);
    // And it counts the questions instead of inventing a generic list.
    expect(find.text('3 questions to answer'), findsOneWidget);
    expect(find.text('Residents of at least 6 months.'), findsOneWidget);
  });

  testWidgets('answering the schema sends form_data, not a free-text purpose',
      (tester) async {
    final api = _FakeApi(clearanceDoc());
    final session = await _session();
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);

    await tester.pumpWidget(_app(RequestFormScreen(
      api: api,
      docId: 7,
      sync: sync,
      onNavigate: (v, {docId, requestId, refNo, draftId}) {},
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // The schema has a `purpose` question, so the legacy free-text field is
    // not rendered a second time.
    expect(find.text('Purpose of request'), findsNothing);
    expect(find.text('Purpose *'), findsOneWidget);
    expect(find.text('Full name *'), findsOneWidget);
    expect(find.text('I certify this is true *'), findsOneWidget);

    // Pick the select option, type the name.
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Employment').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Maria Santos');
    await tester.pump();

    // A required file slot is still empty, so Review must refuse.
    await tester.tap(find.text('Review Request'));
    await tester.pumpAndSettle();
    expect(find.text('Valid ID is required.'), findsWidgets);

    // Tick the certification; the file slot is still missing.
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Review Request'));
    await tester.pumpAndSettle();
    expect(find.text('Valid ID is required.'), findsWidgets);
    expect(api.posted, isEmpty);
  });

  testWidgets('a schema without slots submits straight from the form',
      (tester) async {
    final doc = clearanceDoc();
    (doc['schema'] as Map)['attachments'] = [];
    doc['requirements'] = [];
    final api = _FakeApi(doc);
    final session = await _session();
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);

    await tester.pumpWidget(_app(RequestFormScreen(
      api: api,
      docId: 7,
      sync: sync,
      onNavigate: (v, {docId, requestId, refNo, draftId}) {},
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scholarship').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Maria Santos');
    await tester.tap(find.byType(Checkbox));
    await tester.pump();

    await tester.tap(find.text('Review Request'));
    await tester.pumpAndSettle();
    // The review shows the answers with the schema's own labels.
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Maria Santos'), findsOneWidget);

    await tester.tap(find.text('Submit Request'));
    await tester.pumpAndSettle();
    expect(api.posted, hasLength(1));
    final body = api.posted.single;
    expect(body['document_type_id'], 7);
    expect(body['client_token'], startsWith('draft-'));
    expect(body['form_data'], {
      'purpose': 'Scholarship',
      'full_name': 'Maria Santos',
      'information_is_true': true,
    });
    // The legacy free-text column is filled from the schema's own `purpose`
    // answer, so the resident answered once and both places agree.
    expect(body['purpose'], 'Scholarship');
  });

  test('offline drafts carry the answers for later sync', () async {
    // A parked draft replays through the same endpoint as an online submit, so
    // its JSON must carry `form_data` — otherwise the answers are lost while
    // the resident is offline.
    final draft = RequestDraft(
      id: 'abc123',
      userId: 3,
      docId: 7,
      docName: 'Barangay Clearance',
      purpose: 'Employment',
      formData: const {'purpose': 'Employment', 'full_name': 'Maria Santos'},
      createdAt: DateTime(2026, 10, 30),
    );
    final json = draft.toRequestJson();
    expect(json['form_data'], {
      'purpose': 'Employment',
      'full_name': 'Maria Santos',
    });

    // A round trip through the on-device store keeps them.
    final restored = RequestDraft.fromJson(
        jsonDecode(jsonEncode(draft.toJson())) as Map<String, dynamic>);
    expect(restored.formData, draft.formData);
  });

  testWidgets('client validation mirrors the server rules', (tester) async {
    final schema = DocumentSchema.fromDocumentType(clearanceDoc());
    expect(
        schema.validateAnswers({
          'full_name': 'x' * 81,
          'information_is_true': 'yes',
        })['full_name'],
        contains('80'));
    expect(schema.validateAnswers({'purpose': 'Nope'})['purpose'],
        'Choose one of the listed options.');
    expect(
        schema.validateAnswers({
          'purpose': 'Employment',
          'full_name': 'Maria Santos',
          'information_is_true': true,
        }),
        isEmpty);

    // Blank optional answers are dropped, not sent as empty strings.
    expect(
        DocumentSchema.cleanAnswers(schema, {
          'purpose': 'Employment',
          'full_name': '  ',
          'information_is_true': false,
        }),
        {'purpose': 'Employment', 'information_is_true': false});
  });

  testWidgets('every field type in the schema gets its own input',
      (tester) async {
    final doc = clearanceDoc();
    (doc['schema'] as Map)['fields'] = [
      {'key': 'full_name', 'type': 'text', 'label': 'Full name', 'required': true},
      {'key': 'notes', 'type': 'textarea', 'label': 'Notes', 'required': false},
      {'key': 'years', 'type': 'number', 'label': 'Years', 'required': false},
      {'key': 'birthdate', 'type': 'date', 'label': 'Birthdate', 'required': false},
      {
        'key': 'purpose',
        'type': 'select',
        'label': 'Purpose',
        'required': true,
        'options': ['Employment', 'Scholarship'],
      },
      {
        'key': 'agree',
        'type': 'checkbox',
        'label': 'I certify this is true',
        'required': true,
      },
    ];
    (doc['schema'] as Map)['attachments'] = [];
    doc['requirements'] = [];
    final api = _FakeApi(doc);
    final session = await _session();
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);

    await tester.pumpWidget(_app(RequestFormScreen(
      api: api,
      docId: 7,
      sync: sync,
      onNavigate: (v, {docId, requestId, refNo, draftId}) {},
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // text, textarea, number, date -> TextFields; select -> dropdown;
    // checkbox -> CheckboxListTile.
    expect(find.byType(TextField), findsNWidgets(4));
    expect(find.byType(DropdownButtonFormField<String>), findsWidgets);
    expect(find.byType(CheckboxListTile), findsOneWidget);
    expect(find.text('Full name *'), findsOneWidget);
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Birthdate'), findsOneWidget);
    // The date field carries a picker affordance, the others do not.
    expect(find.byTooltip('Pick a date'), findsOneWidget);
    // A textarea is multi-line, a number is not.
    final fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields[1].maxLines, 4);
    expect(fields[2].keyboardType,
        const TextInputType.numberWithOptions(decimal: true));
  });

  testWidgets('server field errors land on the offending input',
      (tester) async {
    final doc = clearanceDoc();
    (doc['schema'] as Map)['attachments'] = [];
    doc['requirements'] = [];
    final api = _FakeApi(
      doc,
      postError: ApiException('Please complete the required fields.', 422,
          errors: {'full_name': 'Must be at most 80 characters.'}),
    );
    final session = await _session();
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);

    await tester.pumpWidget(_app(RequestFormScreen(
      api: api,
      docId: 7,
      sync: sync,
      onNavigate: (v, {docId, requestId, refNo, draftId}) {},
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Employment').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Maria Santos');
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('Review Request'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit Request'));
    await tester.pumpAndSettle();

    // The client thought it was fine, the server did not: its message is shown
    // on the field, and the form returns to the questions.
    expect(find.text('Must be at most 80 characters.'), findsOneWidget);
    expect(find.text('Request details'), findsOneWidget);
  });
}
