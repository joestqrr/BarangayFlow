// Phase B staff catalog: the editor saves a *draft*, and only publishing makes
// it live. The server re-validates both, so these tests check the payload the
// editor sends and that a server-side schema error is surfaced to staff.
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/screens/staff/staff_catalog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> row({bool withDraft = false}) => {
      'id': 4,
      'name': 'Barangay Clearance',
      'is_active': true,
      'published_version_id': 11,
      'description': 'Proof of residency.',
      'fee_note': 'PHP 20',
      'published': {
        'id': 11,
        'version_number': 1,
        'status': 'published',
        'name': 'Barangay Clearance',
        'description': 'Proof of residency.',
        'fee_note': 'PHP 20',
        'processing_time_note': '1 day',
        'schema': {
          'version': 1,
          'fields': [
            {
              'key': 'purpose',
              'type': 'select',
              'label': 'Purpose',
              'required': true,
              'options': ['Employment', 'Scholarship'],
            }
          ],
          'attachments': [
            {
              'key': 'valid_id',
              'label': 'Valid ID',
              'required': true,
              'max_mb': 5,
              'accept': ['jpg', 'png'],
            }
          ],
        },
      },
      'draft': withDraft
          ? {
              'id': 12,
              'version_number': 2,
              'status': 'draft',
              'name': 'Barangay Clearance',
              'description': 'Proof of residency.',
              'fee_note': 'PHP 20',
              // A new draft starts as a copy of the live version.
              'schema': (row()['published'] as Map)['schema'],
            }
          : null,
    };

class FakeApi extends ApiClient {
  FakeApi({this.rows = const [], this.putError})
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  final List<Map<String, dynamic>> rows;
  final ApiException? putError;

  final List<MapEntry<String, Map<String, dynamic>>> puts = [];
  final List<String> publishes = [];
  final List<MapEntry<String, Map<String, dynamic>>> posts = [];

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/admin/document-types' || path == '/api/document-types') {
      return {'success': true, 'data': rows};
    }
    return {'success': true, 'data': []};
  }

  @override
  Future<dynamic> put(String path, [Map<String, dynamic>? data]) async {
    final err = putError;
    if (err != null) throw err;
    puts.add(MapEntry(path, Map<String, dynamic>.from(data ?? {})));
    return {'success': true, 'message': 'Draft saved.'};
  }

  @override
  Future<dynamic> post(String path, [Map<String, dynamic>? data]) async {
    if (path.endsWith('/publish')) {
      publishes.add(path);
      return {
        'success': true,
        'message': 'Published version 2. Changes apply to new requests only.',
        'data': row(),
      };
    }
    posts.add(MapEntry(path, Map<String, dynamic>.from(data ?? {})));
    return {
      'success': true,
      'data': {'id': 99},
      'message': 'Document type created as a draft.',
    };
  }
}

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

/// A tall surface: the editor is a scrollable dialog and a 800x600 window
/// pushes its footer buttons below the fold.
Future<void> _bigWindow(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

/// The editor body scrolls; a finder inside it must be revealed before use.
Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(clearApiCache);

  testWidgets('the list shows the live version and any pending draft',
      (tester) async {
    await _bigWindow(tester);
    final api = FakeApi(rows: [row(withDraft: true)]);
    await tester.pumpWidget(_app(CatalogPage(
        api: api, canEdit: true, canPublish: true)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Live v1'), findsOneWidget);
    expect(find.text('Draft v2'), findsOneWidget);
    expect(find.text('Publish'), findsOneWidget);
    expect(find.text('Edit draft'), findsOneWidget);
  });

  testWidgets('staff without catalog.publish never sees Publish',
      (tester) async {
    await _bigWindow(tester);
    final api = FakeApi(rows: [row(withDraft: true)]);
    await tester.pumpWidget(_app(CatalogPage(
        api: api, canEdit: true, canPublish: false)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Publish'), findsNothing);
    expect(find.text('Edit draft'), findsOneWidget);
  });

  testWidgets('without catalog.edit the catalog is read-only', (tester) async {
    final api = FakeApi(rows: [row()]);
    await tester.pumpWidget(_app(CatalogPage(
        api: api, canEdit: false, canPublish: false)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Read-only'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    // A resident-shaped list has no version summaries to show.
    expect(api.puts, isEmpty);
  });

  testWidgets('saving edits the existing draft instead of touching the live one',
      (tester) async {
    await _bigWindow(tester);
    final api = FakeApi(rows: [row(withDraft: true)]);
    await tester.pumpWidget(_app(CatalogPage(
        api: api, canEdit: true, canPublish: true)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Edit draft'));
    await tester.pumpAndSettle();

    // The editor starts from the draft's content, not a blank page.
    expect(find.textContaining('Editing draft v2'), findsOneWidget);

    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();

    expect(api.puts, hasLength(1));
    final path = api.puts.single.key;
    final body = api.puts.single.value;
    expect(path, '/api/admin/document-types/4/draft');
    expect(body['name'], 'Barangay Clearance');
    // The schema round-trips: the live question and slot are still there.
    final schema = body['schema'] as Map;
    expect((schema['fields'] as List).first['key'], 'purpose');
    expect((schema['attachments'] as List).first['key'], 'valid_id');
    // Saving without publishing never calls the publish endpoint.
    expect(api.publishes, isEmpty);
  });

  testWidgets('publishing saves the draft first, then goes live',
      (tester) async {
    await _bigWindow(tester);
    final api = FakeApi(rows: [row()]);
    await tester.pumpWidget(_app(CatalogPage(
        api: api, canEdit: true, canPublish: true)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    // Editing a live type says where the changes land.
    expect(find.textContaining('changes go to a new draft'), findsOneWidget);

    await tester.tap(find.text('Save & publish'));
    await tester.pumpAndSettle();

    expect(api.puts, hasLength(1));
    expect(api.publishes, ['/api/admin/document-types/4/publish']);
  });

  testWidgets('a server schema error is shown on the offending row',
      (tester) async {
    await _bigWindow(tester);
    final api = FakeApi(
      rows: [row(withDraft: true)],
      putError: ApiException('The schema is invalid.', 422, errors: {
        'fields[0].type': 'Unsupported field type.',
      }),
    );
    await tester.pumpWidget(_app(CatalogPage(
        api: api, canEdit: true, canPublish: false)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('Edit draft'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();

    expect(find.text('The schema is invalid.'), findsOneWidget);
    expect(find.text('• Unsupported field type.'), findsOneWidget);
    // The editor stays open so the mistake can be fixed — nothing published.
    expect(find.text('Save draft'), findsOneWidget);
    expect(api.publishes, isEmpty);
  });

  testWidgets('a new type is created as a draft', (tester) async {
    await _bigWindow(tester);
    final api = FakeApi(rows: [row()]);
    await tester.pumpWidget(_app(CatalogPage(
        api: api, canEdit: true, canPublish: false)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('New type'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Certificate of Indigency');
    final addQuestion = find.text('Add question');
    await _reveal(tester, addQuestion);
    await tester.tap(addQuestion);
    await tester.pumpAndSettle();
    final questionField = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'Question');
    await _reveal(tester, questionField);
    await tester.enterText(questionField, 'Full name');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();

    expect(api.posts, hasLength(1));
    final body = api.posts.single.value;
    expect(body['name'], 'Certificate of Indigency');
    final field = (body['schema'] as Map)['fields'][0];
    expect(field['label'], 'Full name');
    // A blank key is derived from the label so staff never type snake_case.
    expect(field['key'], 'full_name');
    expect(api.puts, isEmpty);
  });
}