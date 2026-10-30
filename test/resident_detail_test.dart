// Resident detail timeline + success deep-link regression tests (offline).
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/screens/resident/resident_flow.dart';
import 'package:barangay_flow/screens/resident/resident_lists.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/display_date.dart';

Map<String, dynamic> _detail({
  required int id,
  required String status,
  String? staffRemarks,
}) =>
    {
      'id': id,
      'reference_number': 'BF-2026-0000$id',
      'document_type_id': 1,
      'document_type': 'Barangay Clearance',
      'purpose': 'Testing $id',
      'request_type': 'Employment',
      'status': status,
      'staff_remarks': staffRemarks,
      'pickup_instructions': null,
      'created_at': '2026-10-16T20:36:00.028880',
      'updated_at': '2026-10-16T20:36:00.028880',
      'attachments': [],
    };

Map<String, dynamic> _hist(String prev, String next, String at,
        [String? remarks]) =>
    {
      'id': 1,
      'prev_status': prev,
      'new_status': next,
      'remarks': remarks,
      'created_at': at,
    };

class _FakeDetailApi extends ApiClient {
  _FakeDetailApi({required this.detail, required this.history})
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  final Map<String, dynamic> detail;
  final List<Map<String, dynamic>> history;

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/requests/7') {
      return {'success': true, 'data': detail};
    }
    if (path == '/api/requests/7/history') {
      return {'success': true, 'data': history};
    }
    throw ApiException('not found', 404);
  }
}

Future<void> _pumpDetail(
  WidgetTester tester, {
  required String status,
  required List<Map<String, dynamic>> history,
  String? staffRemarks,
}) async {
  clearApiCache();
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: RequestDetailScreen(
        api: _FakeDetailApi(
          detail: _detail(id: 7, status: status, staffRemarks: staffRemarks),
          history: history,
        ),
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
  /// Timeline node labels render at 12px (AppTokens.fsSmall); the summary
  /// ApiStatusChip showing the same status renders at 11px (fsMeta) — this
  /// scopes assertions to the timeline. Sizes from the type-scale pass.
  Finder node(String s) => find.byWidgetPredicate((w) =>
      w is Text &&
      w.data == s &&
      (w.style?.fontSize ?? 0) == 12);

  testWidgets('fresh request shows full pipeline with upcoming nodes',
      (tester) async {
    await _pumpDetail(tester, status: 'Submitted', history: [
      _hist('None', 'Submitted', '2026-10-16T20:36:00.028880'),
    ]);

    // All five stages are visible, not just Submitted.
    for (final s in [
      'Submitted',
      'Under Review',
      'Processing',
      'Ready for Pickup',
      'Completed',
    ]) {
      expect(node(s), findsOneWidget, reason: 'missing node $s');
    }
    // Upcoming stages are marked pending.
    expect(find.text('Pending'), findsNWidgets(4));
    // Raw ISO timestamps are never shown.
    expect(find.textContaining('T20:36'), findsNothing);
    expect(find.textContaining('2026-10-16T'), findsNothing);
    // Human-readable timestamp instead.
    expect(
      find.textContaining(shownDate('2026-10-16T20:36:00.028880')),
      findsWidgets,
    );
  });

  testWidgets('mid-pipeline request marks done/current/upcoming',
      (tester) async {
    await _pumpDetail(tester, status: 'Processing', history: [
      _hist('None', 'Submitted', '2026-10-16T20:36:00'),
      _hist('Submitted', 'Under Review', '2026-10-17T09:00:00'),
      _hist('Under Review', 'Processing', '2026-10-17T10:30:00'),
    ]);

    expect(node('Processing'), findsOneWidget);
    expect(find.text('Pending'), findsNWidgets(2)); // pickup + completed
    expect(
      find.textContaining(shownDate('2026-10-17T10:30:00')),
      findsWidgets,
    );
  });

  testWidgets('needs-correction branches with actionable node',
      (tester) async {
    await _pumpDetail(
      tester,
      status: 'Needs Correction',
      staffRemarks: 'ID photo is blurry',
      history: [
        _hist('None', 'Submitted', '2026-10-16T20:36:00'),
        _hist('Submitted', 'Under Review', '2026-10-17T09:00:00'),
        _hist('Under Review', 'Needs Correction', '2026-10-17T11:00:00',
            'ID photo is blurry'),
      ],
    );

    expect(node('Needs Correction'), findsOneWidget);
    expect(find.text('ID photo is blurry'), findsWidgets);
    // Later stages still shown as upcoming (request can move forward).
    expect(node('Processing'), findsOneWidget);
    // Resubmit action is available.
    expect(find.text('Resubmit for review'), findsOneWidget);
  });

  testWidgets('rejected request ends the pipeline (no future stages)',
      (tester) async {
    await _pumpDetail(tester, status: 'Rejected', history: [
      _hist('None', 'Submitted', '2026-10-16T20:36:00'),
      _hist('Submitted', 'Under Review', '2026-10-17T09:00:00'),
      _hist('Under Review', 'Rejected', '2026-10-17T12:00:00', 'Invalid'),
    ]);

    expect(node('Rejected'), findsOneWidget);
    expect(node('Completed'), findsNothing);
    expect(find.text('Pending'), findsNothing);
  });

  testWidgets('success "Track my request" deep-links to the new detail',
      (tester) async {
    String? view;
    int? rid;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SuccessScreen(
          refNo: 'BF-2026-00007',
          requestId: 7,
          onNavigate: (v, {docId, requestId, refNo, draftId}) {
            view = v;
            rid = requestId;
          },
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 800));

    final btn = find.text('Track my request');
    expect(btn, findsOneWidget);
    await tester.ensureVisible(btn);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(btn);
    await tester.pump();
    expect(view, 'detail');
    expect(rid, 7);
  });

  testWidgets('success without id falls back to the requests list',
      (tester) async {
    String? view;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SuccessScreen(
          refNo: 'BF-2026-00007',
          onNavigate: (v, {docId, requestId, refNo, draftId}) => view = v,
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 800));

    final btn = find.text('Track my request');
    expect(btn, findsOneWidget);
    await tester.ensureVisible(btn);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(btn);
    await tester.pump();
    expect(view, 'requests');
  });
}
