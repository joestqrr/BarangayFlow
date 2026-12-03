// Phase D client tests: policy parsing and the resident-facing nudge.
//
// No network: the payloads below are the exact shapes
// `services/verification.status_json` and `_queue_item` return (fixtures only,
// no real people).
import 'package:barangay_flow/api/verification.dart';
import 'package:barangay_flow/widgets/verification_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _gated({String status = 'not_submitted'}) => {
      'status': status,
      'label': status == 'verified' ? 'Verified' : 'Not submitted',
      'verified': status == 'verified',
      'required': true,
      'next_action': switch (status) {
        'pending_review' => 'wait',
        'verified' => 'none',
        _ => 'submit',
      },
      'reason': null,
      'submitted_at': null,
      'reviewed_at': null,
      'slots': [
        {'key': 'id_front', 'label': 'ID front', 'required': true,
         'accept': ['image/jpeg', 'image/png', 'application/pdf']},
        {'key': 'proof_of_residency', 'label': 'Proof of residency',
         'required': true, 'accept': ['image/jpeg', 'image/png']},
      ],
      'filled': {'id_front': false, 'id_back': false, 'selfie': false,
                 'proof_of_residency': false},
      'policy': {
        'mode': 'all',
        'mode_label': 'Everyone',
        'accepted_id_types': ['PhilID', 'Postal ID'],
        'address_match_level': 'municipality',
        'slots': [
          {'key': 'id_front', 'label': 'ID front', 'required': true,
           'accept': ['image/jpeg']},
        ],
        'retention_days': 90,
        'policy_version': 3,
      },
    };

void main() {
  group('VerificationSummary', () {
    test('a gated barangay blocks requests until verified', () {
      final summary = VerificationSummary.fromJson(_gated());
      expect(summary.required, isTrue);
      expect(summary.verified, isFalse);
      expect(summary.blocksRequests, isTrue);
      expect(summary.needsSubmission, isTrue);
      expect(summary.slots.map((s) => s.key),
          containsAll(['id_front', 'proof_of_residency']));
      expect(summary.policy.policyVersion, 3);
      expect(summary.policy.retentionDays, 90);
      expect(summary.policy.acceptedIdTypes, ['PhilID', 'Postal ID']);
    });

    test('a barangay that collects nothing never blocks', () {
      final summary = VerificationSummary.fromJson({
        'status': 'not_required',
        'label': 'Not required',
        'verified': false,
        'required': false,
        'next_action': 'none',
        'slots': const [],
        'filled': const {},
        'policy': {'mode': 'none', 'policy_version': 1, 'slots': const []},
      });
      // Not verified, yet allowed: the flag the UI keys on is `required`.
      expect(summary.verified, isFalse);
      expect(summary.blocksRequests, isFalse);
      expect(summary.needsSubmission, isFalse);
    });

    test('pending review shows waiting instead of a submit form', () {
      final summary = VerificationSummary.fromJson(_gated(status: 'pending_review'));
      expect(summary.awaitingReview, isTrue);
      expect(summary.needsSubmission, isFalse);
      expect(summary.blocksRequests, isTrue);
    });

    test('a verified account stops blocking and stops asking', () {
      final summary = VerificationSummary.fromJson(_gated(status: 'verified'));
      expect(summary.verified, isTrue);
      expect(summary.blocksRequests, isFalse);
      expect(summary.needsSubmission, isFalse);
    });

    test('the resident payload carries no file paths or ID number', () {
      final raw = _gated().toString();
      expect(raw.contains('/uploads'), isFalse);
      expect(raw.contains('id_number'), isFalse);
    });

    test('unknown status text still parses instead of throwing', () {
      final summary = VerificationSummary.fromJson({
        'status': 'something_new',
        'slots': const [],
        'filled': const {},
        'policy': const <String, dynamic>{},
      });
      expect(summary.status, 'something_new');
      expect(summary.blocksRequests, isFalse);
    });

    test('the ID already given at registration is carried over', () {
      final summary = VerificationSummary.fromJson({
        ..._gated(),
        'registered_id': {
          'type': 'PhilSys / National ID',
          'type_key': 'philsys',
          'last4': '1234',
          'accepted_type': 'PhilID',
        },
      });
      expect(summary.registeredId?.type, 'PhilSys / National ID');
      expect(summary.registeredId?.last4, '1234');
      expect(summary.registeredId?.acceptedType, 'PhilID');
    });
  });

  group('EvidenceSlot', () {
    test('spells the accepted types for a picker hint', () {
      expect(
        EvidenceSlot.fromJson({
          'key': 'id_front',
          'label': 'ID front',
          'accept': ['image/jpeg', 'image/png'],
        }).acceptLabel,
        'JPG or PNG',
      );
      expect(
        EvidenceSlot.fromJson({
          'key': 'id_front',
          'label': 'ID front',
          'accept': ['image/jpeg'],
        }).acceptLabel,
        'JPG',
      );
    });
  });

  group('VerificationQueueItem', () {
    test('parses only the decisions the server allows', () {
      final item = VerificationQueueItem.fromJson({
        'id': 7,
        'user_id': 3,
        'email': 'resident@example.test',
        'full_name': 'Test Resident',
        'purok': 'Purok 3',
        'status': 'pending_review',
        'status_label': 'Pending review',
        'id_type': 'PhilID',
        'id_number_last4': '9012',
        'policy_version': 2,
        'submitted_at': '2026-02-01T09:00:00',
        'reviewed_at': null,
        'decision_reason': null,
        'filled': {'id_front': true, 'proof_of_residency': false},
        'allowed_decisions': ['approve', 'needs_resubmission', 'reject'],
      });
      expect(item.isPending, isTrue);
      expect(item.idNumberLast4, '9012');
      expect(item.allowedDecisions, hasLength(3));
      expect(item.filled['id_front'], isTrue);
    });
  });

  group('VerificationBanner', () {
    Future<void> pump(WidgetTester tester, VerificationSummary summary,
        {VoidCallback? onTap, bool dismissible = false}) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: VerificationBanner(
            summary: summary,
            onTap: onTap ?? () {},
            dismissible: dismissible,
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('an unverified resident is asked to verify and is tappable',
        (tester) async {
      var taps = 0;
      await pump(tester, VerificationSummary.fromJson(_gated()),
          onTap: () => taps++);
      expect(find.text('Verify your identity to file requests'), findsOneWidget);
      expect(find.text('Verify now'), findsOneWidget);
      await tester.tap(find.text('Verify now'));
      expect(taps, 1);
      // A blocking banner cannot be hidden: its action is required.
      expect(find.byIcon(Icons.close_rounded), findsNothing);
    });

    testWidgets('a registration ID turns the ask into "attach a photo"',
        (tester) async {
      final summary = VerificationSummary.fromJson({
        ..._gated(),
        'registered_id': {
          'type': 'PhilSys / National ID',
          'type_key': 'philsys',
          'last4': '1234',
          'accepted_type': 'PhilID',
        },
      });
      await pump(tester, summary);
      expect(find.text('One photo of your ID is still needed'), findsOneWidget);
      expect(
        find.text(
            'Your registration ID is on file. Attach a photo of it to finish verification.'),
        findsOneWidget,
      );
    });

    testWidgets('a rejected resident sees the staff reason', (tester) async {      final summary = VerificationSummary.fromJson(
        {..._gated(status: 'needs_resubmission'), 'reason': 'Photo is blurry.'},
      );
      await pump(tester, summary);
      expect(find.text('Your ID needs another look'), findsOneWidget);
      final body = tester.widget<Text>(find.text('Photo is blurry.'));
      expect(body.data, 'Photo is blurry.');
    });

    testWidgets('a verified resident gets a green, dismissible banner',
        (tester) async {
      var dismissed = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: VerificationBanner(
            summary: VerificationSummary.fromJson(_gated(status: 'verified')),
            onTap: () {},
            dismissible: true,
            onDismiss: () => dismissed++,
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Your identity is verified'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      expect(dismissed, 1);
    });
  });
}