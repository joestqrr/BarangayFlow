// Regression test for the reported symptom:
//   Home -> transition -> skeleton -> transition to Profile
//
// Every page fetched in initState and rendered a ShimmerCard while pending,
// so leaving Home and coming back dropped straight into the loading state
// even though the data had just loaded. With the fetch cache, a revisited
// page mounts straight into its content.
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/screens/resident/resident_lists.dart';
import 'package:barangay_flow/widgets/figma_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Backs both ResidentHome and RequestListScreen with one in-memory API.
class _FakeApi extends ApiClient {
  _FakeApi() : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  int requestListCalls = 0;

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    if (path == '/api/document-types') {
      return {
        'success': true,
        'data': [
          {'id': 1, 'name': 'Barangay Clearance'}
        ],
      };
    }
    if (path == '/api/requests') {
      requestListCalls++;
      return {
        'success': true,
        'data': {
          'items': [
            {
              'id': 1,
              'reference_number': 'BF-2026-000001',
              'document_type_id': 1,
              'document_type': 'Barangay Clearance',
              'purpose': 'Employment requirement',
              'request_type': null,
              'status': 'Processing',
              'staff_remarks': null,
              'pickup_instructions': null,
              'created_at': '2026-01-05T08:00:00',
              'updated_at': '2026-01-06T09:00:00',
              'resident_user_id': 10,
              'attachments': [],
              'resident': {
                'id': 10,
                'email': 'resident@example.com',
                'full_name': 'Maria Santos',
              },
            },
          ],
          'page': 1,
          'per_page': 20,
          'total': 1,
          'pages': 1,
        },
      };
    }
    return {'success': true, 'data': []};
  }
}

void main() {
  testWidgets('returning to a page does not show the loading skeleton again',
      (tester) async {
    final api = _FakeApi();

    // A phone-sized viewport: the page lays itself out for one and blows
    // up on the bare 800x600 test surface.
    Future<void> mount() => tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 390,
                height: 844,
                child: RequestListScreen(
                  api: api,
                  sync: OfflineSync(session: AuthSession(api: api)),
                  onNavigate: (_, {docId, requestId, refNo, draftId}) {},
                ),
              ),
            ),
          ),
        );

    // Mount the requests list once (first visit shows the skeleton).
    await mount();
    expect(find.byType(ShimmerCard), findsWidgets);

    await tester.pumpAndSettle();
    expect(find.text('BF-2026-000001'), findsOneWidget);
    final callsAfterFirstVisit = api.requestListCalls;
    expect(callsAfterFirstVisit, 1);

    // Unmount it, exactly like navigating away does.
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pumpAndSettle();

    // Mount a fresh instance - the revisited page.
    await mount();
    // No skeleton at all, not even for one frame.
    await tester.pump();
    expect(find.byType(ShimmerCard), findsNothing);
    expect(find.text('BF-2026-000001'), findsOneWidget);
    // And the network was not hit again.
    expect(api.requestListCalls, callsAfterFirstVisit);

    await tester.pumpAndSettle();
  });
}



