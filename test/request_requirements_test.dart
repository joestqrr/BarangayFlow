// Phase B resident detail: submitted answers come from the request's own terms
// snapshot, and the requirement checklist shows which slots are still missing.
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/screens/resident/resident_lists.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _detail({bool withFile = false}) => {
      'id': 7,
      'reference_number': 'POB9-2026-000007',
      'document_type_id': 1,
      'document_type_version_id': 11,
      'document_type': 'Barangay Clearance',
      'purpose': 'Employment',
      'request_type': null,
      'status': 'Submitted',
      'staff_remarks': null,
      'pickup_instructions': null,
      'created_at': '2026-10-16T20:36:00',
      'updated_at': '2026-10-16T20:36:00',
      'form_data': {
        'full_name': 'Maria Santos',
        'purpose': 'Employment',
        'information_is_true': true,
        'purok': 'Purok 3',
      },
      'terms': {
        'name': 'Barangay Clearance',
        'version_number': 1,
        'schema_version': 1,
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
            {'key': 'full_name', 'type': 'text', 'label': 'Full name', 'required': true},
            {
              'key': 'information_is_true',
              'type': 'checkbox',
              'label': 'I certify this is true',
              'required': true,
            },
          ],
          'attachments': [
            {'key': 'valid_id', 'label': 'Valid ID', 'required': true},
            {
              'key': 'proof_of_residency',
              'label': 'Proof of residency',
              'required': false,
            },
          ],
        },
      },
      'requirements': [
        {
          'key': 'valid_id',
          'label': 'Valid ID',
          'required': true,
          'fulfilled': withFile,
          'attachment_id': withFile ? 4 : null,
        },
        {
          'key': 'proof_of_residency',
          'label': 'Proof of residency',
          'required': false,
          'fulfilled': false,
          'attachment_id': null,
        },
      ],
      'requirements_complete': withFile,
      'attachments': withFile
          ? [
              {
                'id': 4,
                'file_name': 'id.png',
                'mime_type': 'image/png',
                'size_bytes': 2048,
                'requirement_key': 'valid_id',
              }
            ]
          : [],
    };

class _FakeApi extends ApiClient {
  _FakeApi(this.detail)
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  final Map<String, dynamic> detail;

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/requests/7') {
      return {'success': true, 'data': detail};
    }
    if (path == '/api/requests/7/history') {
      return {
        'success': true,
        'data': [
          {
            'id': 1,
            'prev_status': 'None',
            'new_status': 'Submitted',
            'remarks': null,
            'created_at': '2026-10-16T20:36:00',
          }
        ],
      };
    }
    throw ApiException('not found', 404);
  }
}

Future<void> _pump(WidgetTester tester, {bool withFile = false}) async {
  clearApiCache();
  tester.view.physicalSize = const Size(1100, 1900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: RequestDetailScreen(
        api: _FakeApi(_detail(withFile: withFile)),
        requestId: 7,
        onNavigate: (_, {docId, requestId, refNo, draftId}) {},
      ),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('answers are labelled by the snapshot, not the live catalog',
      (tester) async {
    await _pump(tester);

    expect(find.text('Your answers'), findsOneWidget);
    expect(find.text('v1'), findsOneWidget);
    expect(find.text('Full name'), findsOneWidget);
    expect(find.text('Maria Santos'), findsOneWidget);
    // A boolean answer reads as prose, not "true".
    expect(find.text('Yes'), findsOneWidget);
    // The checkbox's own snapshot label is used.
    expect(find.text('I certify this is true'), findsOneWidget);
    // `purok` is not in the snapshot schema (it arrived from a newer draft):
    // the answer is still shown rather than silently dropped.
    expect(find.text('purok'), findsOneWidget);
    expect(find.text('Purok 3'), findsOneWidget);
  });

  testWidgets('the checklist shows missing and fulfilled slots',
      (tester) async {
    await _pump(tester);

    expect(find.text('Requirements (0/2)'), findsOneWidget);
    expect(find.text('Required — not attached yet'), findsOneWidget);
    expect(find.text('Optional'), findsOneWidget);
    // A missing required slot offers Attach; nothing is downloadable yet.
    expect(find.text('Attach'), findsNWidgets(2));
    expect(find.byTooltip('Download'), findsNothing);
  });

  testWidgets('a fulfilled slot shows its file and a download action',
      (tester) async {
    await _pump(tester, withFile: true);

    expect(find.text('Requirements (1/2)'), findsOneWidget);
    expect(find.text('id.png'), findsOneWidget);
    expect(find.byTooltip('Download'), findsOneWidget);
    // The fulfilled slot now offers Replace instead of Attach.
    expect(find.text('Replace'), findsOneWidget);
  });
}