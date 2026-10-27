// Repro: staff Requests queue rendering against a fake API.
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/screens/staff/staff_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _item(int i, String status, {int type = 1}) => {
      'id': i,
      'reference_number': 'BF-2026-00000$i',
      'document_type_id': type,
      'document_type':
          type == 1 ? 'Barangay Clearance' : 'Certificate of Residency',
      'purpose': 'Testing $i',
      'request_type': null,
      'status': status,
      'staff_remarks': null,
      'pickup_instructions': null,
      'created_at': '2026-01-05T08:00:00',
      'updated_at': '2026-01-06T09:00:00',
      'resident_user_id': 10 + i,
      'attachments': [],
      'resident': {
        'id': 10 + i,
        'email': 'resident$i@example.com',
        'full_name': 'Resident $i',
      },
    };

class FakeQueueApi extends ApiClient {
  FakeQueueApi()
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  final List<Map<String, dynamic>> all = [
    _item(1, 'Submitted'),
    _item(2, 'Submitted'),
    _item(3, 'Submitted', type: 2),
    _item(4, 'Under Review', type: 2),
  ];

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/document-types') {
      return {
        'success': true,
        'data': [
          {'id': 1, 'name': 'Barangay Clearance'},
          {'id': 2, 'name': 'Certificate of Residency'},
        ],
      };
    }
    if (path == '/api/requests') {
      final status = query?['status'];
      final typeId = query?['document_type_id'];
      var filtered = all.toList();
      if (status != null) {
        filtered = filtered.where((e) => e['status'] == status).toList();
      }
      if (typeId != null) {
        filtered =
            filtered.where((e) => '${e['document_type_id']}' == typeId).toList();
      }
      return {
        'success': true,
        'data': {
          'items': filtered,
          'page': 1,
          'per_page': 10,
          'total': filtered.length,
          'pages': 1,
        },
      };
    }
    throw ApiException('not found', 404);
  }
}

Widget _harness() => MaterialApp(
      home: Scaffold(
        body: StaffRequestsPage(
          api: FakeQueueApi(),
          onNavigate: (_, {requestId, residentId}) {},
        ),
      ),
    );

void main() {
  // The fetch cache is process-global: without this, one test's futures
  // leak into the next through identical cache keys.
  setUp(clearApiCache);

  testWidgets('queue renders rows + header + pagination for 4 items',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('BF-2026-000001'), findsOneWidget);
    expect(find.text('REFERENCE NO.'), findsOneWidget);
    expect(find.textContaining('Showing 1'), findsOneWidget);
  });

  testWidgets('empty filter shows the no-match empty state', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Processing'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('No requests match this filter.'), findsOneWidget);
  });

  testWidgets('completed chip exists and filters the queue', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    final chip = find.text('Completed');
    expect(chip, findsOneWidget);
    await tester.ensureVisible(chip);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(chip);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('No requests match this filter.'), findsOneWidget);
  });

  testWidgets('all document types resets the type filter', (tester) async {
    Future<void> settle() async {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
    }

    Finder menuItem(String label) => find.descendant(
          of: find.byType(PopupMenuItem<int>),
          matching: find.text(label),
        );

    await tester.pumpWidget(_harness());
    await settle();
    expect(find.text('BF-2026-000001'), findsOneWidget);
    expect(find.text('BF-2026-000003'), findsOneWidget);

    // Filter to type 2 via the dropdown menu.
    await tester.tap(find.byTooltip('Filter by document type'));
    await settle();
    await tester.tap(menuItem('Certificate of Residency'));
    await settle();
    expect(find.text('BF-2026-000003'), findsOneWidget);
    expect(find.text('BF-2026-000001'), findsNothing);

    // "All document types" must clear it again (a null menu value is
    // reported as dismissal, so this used to silently do nothing).
    await tester.tap(find.byTooltip('Filter by document type'));
    await settle();
    await tester.tap(menuItem('All document types'));
    await settle();
    expect(find.text('BF-2026-000001'), findsOneWidget);
    expect(find.text('BF-2026-000003'), findsOneWidget);
  });

  testWidgets('cancelled chip exists and filters the queue', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    final chip = find.text('Cancelled');
    expect(chip, findsOneWidget);
    await tester.ensureVisible(chip);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(chip);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('No requests match this filter.'), findsOneWidget);
  });

  testWidgets('needs correction chip exists and filters the queue',
      (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    final chip = find.text('Needs Correction');
    expect(chip, findsOneWidget);
    await tester.ensureVisible(chip);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(chip);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('No requests match this filter.'), findsOneWidget);
  });

  testWidgets('rejected chip exists and filters the queue', (tester) async {
    await tester.pumpWidget(_harness());
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    final chip = find.text('Rejected');
    expect(chip, findsOneWidget);
    await tester.ensureVisible(chip);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(chip);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('No requests match this filter.'), findsOneWidget);
  });
}
