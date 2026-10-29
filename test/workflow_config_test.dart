// Phase C: per-barangay workflow labels, server-driven review actions, and the
// workflow settings form.
//
// The backend re-checks every rule (backend/tests/test_workflow.py); these
// tests prove the client renders what the server said and never invents a
// status string of its own.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/api/workflow.dart';
import 'package:barangay_flow/screens/staff/staff_app.dart';
import 'package:barangay_flow/screens/staff/staff_manage.dart';
import 'package:barangay_flow/widgets/async_widgets.dart';
import 'package:barangay_flow/widgets/status_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> workflowPayload({
  Map<String, String> labels = const {},
  bool cancellation = true,
  List<List<String>> disabled = const [],
  List<String> extraRemarks = const [],
}) {
  final allLabels = {
    for (final s in canonicalStatuses) s: s,
    ...labels,
  };
  final remarks = {
    for (final s in canonicalStatuses)
      s: s == 'Needs Correction' || s == 'Rejected' || extraRemarks.contains(s),
  };
  final disabledKeys = {for (final pair in disabled) '${pair[0]}|${pair[1]}'};
  return {
    'status_labels': allLabels,
    'cancellation_enabled': cancellation,
    'disabled_transitions': disabled,
    'required_remarks': remarks,
    'statuses': [
      for (final s in canonicalStatuses)
        {
          'key': s,
          'label': allLabels[s],
          'terminal': terminalStatuses.contains(s),
          'requires_remarks': remarks[s],
        },
    ],
    'pairs': [
      for (final entry in canonicalTransitions.entries)
        for (final to in entry.value)
          {
            'from': entry.key,
            'to': to,
            'label_from': allLabels[entry.key],
            'label_to': allLabels[to],
            'enabled': !disabledKeys.contains('${entry.key}|$to') &&
                !(to == 'Cancelled' && !cancellation),
          },
    ],
  };
}

Map<String, dynamic> requestPayload({
  String status = 'Under Review',
  String? label,
  List<Map<String, dynamic>>? allowed,
}) =>
    {
      'id': 1,
      'reference_number': 'POB9-2026-000001',
      'document_type': 'Barangay Clearance',
      'purpose': 'Employment',
      'request_type': 'Employment',
      'status': status,
      if (label != null) 'status_label': label,
      // Omitted entirely for a pre-Phase-C cached payload.
      if (allowed != null) 'allowed_transitions': allowed,
      'staff_remarks': null,
      'created_at': '2026-01-05T08:00:00',
      'updated_at': '2026-01-06T09:00:00',
      'attachments': [],
    };

Map<String, dynamic> allowed(String to, {String? label, bool remarks = false}) => {
      'status': to,
      'label': label ?? to,
      'requires_remarks': remarks,
    };

/// Serves one request and records PATCH bodies.
class FakeReviewApi extends ApiClient {
  FakeReviewApi(this.payload)
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  Map<String, dynamic> payload;
  final List<Map<String, dynamic>> patches = [];

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async =>
      {'success': true, 'data': payload};

  @override
  Future<dynamic> patch(String path, [Map<String, dynamic>? data]) async {
    patches.add(Map<String, dynamic>.from(data ?? {}));
    return {'success': true, 'data': payload};
  }
}

/// Serves the admin barangay payload and records the saved config.
class FakeSettingsApi extends ApiClient {
  FakeSettingsApi({this.patchError})
      : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  final ApiException? patchError;
  final List<Map<String, dynamic>> patches = [];
  List<String> warnings = const [];

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async => {
        'success': true,
        'data': {
          'id': 1,
          'name': 'Poblacion 9',
          'slug': 'poblacion-9',
          'reference_prefix': 'POB9',
          'is_active': true,
          'accepting_registrations': true,
          'warnings': warnings,
          'workflow': workflowPayload(labels: {'Under Review': 'For Review'}),
        },
      };

  @override
  Future<dynamic> patch(String path, [Map<String, dynamic>? data]) async {
    patches.add(Map<String, dynamic>.from(data ?? {}));
    final error = patchError;
    if (error != null) throw error;
    return {'success': true, 'data': {'warnings': [], 'workflow': workflowPayload()}};
  }
}

Future<AuthSession> session({bool canEdit = true}) async {
  SharedPreferences.setMockInitialValues({
    'bf_token': 'test-token',
    'bf_user': jsonEncode({
      'id': 7,
      'email': 'admin@example.com',
      'role': 'admin',
      'permissions': canEdit
          ? ['settings.edit', 'requests.review', 'requests.decide']
          : ['requests.review'],
    }),
  });
  final s = AuthSession();
  await s.load();
  return s;
}

Widget headerHarness(ApiClient api) => MaterialApp(
      home: Scaffold(
        body: ReviewHeader(
          api: api,
          requestId: 1,
          onBack: () {},
          onDone: () {},
        ),
      ),
    );

Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  setUp(clearApiCache);

  group('WorkflowConfig', () {
    test('parses labels, the cancellation flag, disabled pairs and remarks', () {
      final config = WorkflowConfig.fromJson(workflowPayload(
        labels: {'Under Review': 'For Review', 'Ready for Pickup': 'Ready for Claim'},
        cancellation: false,
        disabled: [
          ['Under Review', 'Processing']
        ],
        extraRemarks: ['Processing'],
      ));

      expect(config.label('Under Review'), 'For Review');
      expect(config.label('Ready for Pickup'), 'Ready for Claim');
      expect(config.label('Completed'), 'Completed'); // untouched -> canonical
      expect(config.cancellationEnabled, isFalse);
      expect(config.canTransition('Under Review', 'Processing'), isFalse);
      expect(config.canTransition('Under Review', 'Rejected'), isTrue);
      expect(config.canTransition('Submitted', 'Cancelled'), isFalse);
      expect(config.requiresRemarks('Needs Correction'), isTrue);
      expect(config.requiresRemarks('Rejected'), isTrue);
      expect(config.requiresRemarks('Processing'), isTrue);
      expect(config.requiresRemarks('Completed'), isFalse);
      expect(
        config.transitionsFrom('Under Review').map((t) => t.status),
        ['Needs Correction', 'Rejected'],
      );
    });

    test('identity config keeps the canonical lifecycle', () {
      final config = WorkflowConfig.identity();
      expect(config.label('Under Review'), 'Under Review');
      expect(config.cancellationEnabled, isTrue);
      expect(config.canTransition('Submitted', 'Under Review'), isTrue);
      expect(config.canTransition('Submitted', 'Completed'), isFalse);
    });

    test('allowsTransition reads the server list and falls back for old payloads', () {
      final live = requestPayload(allowed: [allowed('Under Review')]);
      expect(allowsTransition(live, 'Under Review'), isTrue);
      expect(allowsTransition(live, 'Cancelled'), isFalse);

      // A pre-Phase-C cached payload has no list: the canonical map applies.
      final cached = requestPayload(status: 'Submitted');
      expect(allowsTransition(cached, 'Cancelled'), isTrue);
    });
  });

  group('labels on screen', () {
    testWidgets('timeline shows configured labels but keeps canonical order',
        (tester) async {
      final req = requestPayload(status: 'Under Review', label: 'For Review');
      final nodes = buildTimelineNodes(
        req,
        [
          {
            'new_status': 'Submitted',
            'created_at': '2026-01-05T08:00:00',
          },
          {
            'new_status': 'Under Review',
            'created_at': '2026-01-06T09:00:00',
          },
        ],
        labels: StatusLabels.fromRequest(req),
      );

      expect(nodes.map((n) => n.label), [
        'Submitted',
        'For Review',
        'Processing',
        'Ready for Pickup',
        'Completed',
      ]);
      // Keys stay canonical: icons and states key off them.
      expect(nodes.map((n) => n.key), statusPipeline);
      expect(nodes[1].state, TimelineState.current);
      expect(nodes[2].state, TimelineState.todo);
      expect(stageIcons[nodes[1].key], isNotNull);
    });

    testWidgets('a status chip renders the configured label', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: ApiStatusChip('Under Review', label: 'For Review')),
      ));
      expect(find.text('For Review'), findsOneWidget);
      expect(find.text('Under Review'), findsNothing);
    });
  });

  group('review actions come from the server', () {
    testWidgets('a disabled transition has no button', (tester) async {
      final api = FakeReviewApi(requestPayload(
        status: 'Under Review',
        label: 'For Review',
        // Processing is disabled in this barangay.
        allowed: [
          allowed('Needs Correction', remarks: true),
          allowed('Rejected', remarks: true),
        ],
      ));
      await tester.pumpWidget(headerHarness(api));
      await settle(tester);

      expect(find.text('For Review'), findsOneWidget); // chip label
      expect(find.text('Approve for processing'), findsNothing);
      expect(find.text('More'), findsOneWidget); // secondary steps remain
    });

    testWidgets('the primary button uses the configured label', (tester) async {
      final api = FakeReviewApi(requestPayload(
        status: 'Processing',
        allowed: [allowed('Ready for Pickup', label: 'Ready for Claim')],
      ));
      await tester.pumpWidget(headerHarness(api));
      await settle(tester);

      expect(find.text('Mark ready for claim'), findsOneWidget);
    });

    testWidgets('required remarks are enforced before the request is sent',
        (tester) async {
      final api = FakeReviewApi(requestPayload(
        status: 'Under Review',
        allowed: [allowed('Processing', remarks: true)],
      ));
      await tester.pumpWidget(headerHarness(api));
      await settle(tester);

      await tester.tap(find.text('Approve for processing'));
      await settle(tester);
      expect(find.text('Remarks (required)'), findsOneWidget);

      // Confirming with an empty remark keeps the dialog open and sends nothing.
      await tester.tap(find.text('Move to Processing'));
      await settle(tester);
      expect(find.text('Remarks are required.'), findsOneWidget);
      expect(api.patches, isEmpty);

      await tester.enterText(find.byType(TextField).first, 'Approved by the captain.');
      await tester.tap(find.text('Move to Processing'));
      await settle(tester);
      expect(api.patches, hasLength(1));
      expect(api.patches.single['status'], 'Processing');
      expect(api.patches.single['remarks'], 'Approved by the captain.');
    });
  });

  group('workflow settings', () {
    testWidgets('shows labels, transitions and server warnings', (tester) async {
      final api = FakeSettingsApi()
        ..warnings = ['Ignored duplicate label "For Review" on "Processing".'];
      final s = await session();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          // The real settings page scrolls; the form is taller than a phone.
          body: SingleChildScrollView(
            child: WorkflowSettingsSection(session: s, api: api),
          ),
        ),
      ));
      await settle(tester);

      final field = tester.widget<TextField>(
          find.byKey(const ValueKey('label-Under Review')));
      expect(field.controller!.text, 'For Review');
      expect(find.textContaining('Ignored duplicate label'), findsOneWidget);
      expect(find.byKey(const ValueKey('transition-Under Review-Processing')),
          findsOneWidget);
    });

    testWidgets('saving sends the edited configuration', (tester) async {
      final api = FakeSettingsApi();
      final s = await session();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          // The real settings page scrolls; the form is taller than a phone.
          body: SingleChildScrollView(
            child: WorkflowSettingsSection(session: s, api: api),
          ),
        ),
      ));
      await settle(tester);

      final chip = find.byKey(const ValueKey('transition-Under Review-Processing'));
      await tester.ensureVisible(chip);
      await settle(tester);
      await tester.tap(chip);
      await settle(tester);

      await tester.ensureVisible(find.byKey(const ValueKey('workflow-save')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('workflow-save')));
      await settle(tester);

      expect(api.patches, hasLength(1));
      final config = api.patches.single['workflow_config'] as Map;
      expect(config['disabled_transitions'], [
        ['Under Review', 'Processing']
      ]);
      expect((config['status_labels'] as Map)['Under Review'], 'For Review');
      expect((config['required_remarks'] as Map)['Rejected'], isTrue);
    });

    testWidgets('a 422 lands on the offending row', (tester) async {
      final api = FakeSettingsApi(
        patchError: ApiException(
          'Workflow configuration was not saved.',
          422,
          errors: {'status_labels.Under Review': 'A label is required.'},
        ),
      );
      final s = await session();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          // The real settings page scrolls; the form is taller than a phone.
          body: SingleChildScrollView(
            child: WorkflowSettingsSection(session: s, api: api),
          ),
        ),
      ));
      await settle(tester);

      await tester.ensureVisible(find.byKey(const ValueKey('workflow-save')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('workflow-save')));
      await settle(tester);

      expect(find.text('A label is required.'), findsOneWidget);
    });

    testWidgets('without settings.edit the section is read-only', (tester) async {
      final api = FakeSettingsApi();
      final s = await session(canEdit: false);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          // The real settings page scrolls; the form is taller than a phone.
          body: SingleChildScrollView(
            child: WorkflowSettingsSection(session: s, api: api),
          ),
        ),
      ));
      await settle(tester);

      expect(find.byKey(const ValueKey('workflow-save')), findsNothing);
      final field = tester.widget<TextField>(
          find.byKey(const ValueKey('label-Under Review')));
      expect(field.enabled, isFalse);
      expect(find.textContaining('Read-only'), findsOneWidget);
    });
  });
}
