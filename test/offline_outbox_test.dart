// Offline outbox behaviour: queue on a dead connection, replay with the same
// idempotency key, park server rejections, and never duplicate a request.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/offline/draft_store.dart';
import 'package:barangay_flow/offline/offline_sync.dart';
import 'package:barangay_flow/offline/request_draft.dart';
import 'package:barangay_flow/screens/resident/resident_flow.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeApi extends ApiClient {
  _FakeApi() : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  bool online = true;
  int status = 201;
  String? code;
  String message = 'Document type is not available.';
  int attempts = 0;
  final posted = <Map<String, dynamic>>[];

  @override
  Future<dynamic> post(String path, [Map<String, dynamic>? data]) async {
    attempts++;
    posted.add(Map<String, dynamic>.from(data ?? {}));
    if (!online) throw Exception('offline');
    if (status >= 400) throw ApiException(message, status, code: code);
    return {
      'success': true,
      'data': {
        'id': 7,
        'reference_number': 'BF-2026-000007',
        'status': 'Submitted',
      },
    };
  }
}

Future<AuthSession> _session() async {
  SharedPreferences.setMockInitialValues({
    'bf_token': 'test-token',
    'bf_user': jsonEncode({
      'id': 42,
      'email': 'resident@example.com',
      'role': 'resident',
    }),
  });
  final session = AuthSession();
  await session.load();
  return session;
}

void main() {
  test('offline submit queues a draft, and sync replays the same token', () async {
    final session = await _session();
    final api = _FakeApi()..online = false;
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);
    await sync.start();

    final outcome = await sync.submit(
      docId: 1,
      docName: 'Barangay Clearance',
      purpose: 'Employment requirement',
    );

    expect(outcome.isQueued, isTrue);
    expect(sync.pendingCount, 1);
    final draft = sync.drafts.single;
    expect(draft.localRef, startsWith('DRAFT-'));
    expect(draft.statusLabel, 'Waiting for internet');
    // The online attempt carried a key; the queued draft must reuse it.
    final attemptedToken = api.posted.single['client_token'];
    expect(attemptedToken, draft.clientToken);

    api.online = true;
    final sent = await sync.syncNow();

    expect(sent, 1);
    expect(sync.drafts, isEmpty);
    expect(api.posted.length, 2);
    expect(api.posted.last['client_token'], attemptedToken);
    // The queued success screen needs the real request the draft became.
    final created = sync.syncedRequestFor(draft.id);
    expect(created?['id'], 7);
    expect(created?['reference_number'], 'BF-2026-000007');
  });

  test('online submit returns the server request without queueing', () async {
    final session = await _session();
    final api = _FakeApi();
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);
    await sync.start();

    final outcome = await sync.submit(
      docId: 1,
      docName: 'Barangay Clearance',
      purpose: 'Work',
    );

    expect(outcome.isQueued, isFalse);
    expect(outcome.request!['reference_number'], 'BF-2026-000007');
    expect(sync.drafts, isEmpty);
  });

  test('a server rejection parks the draft instead of retrying forever', () async {
    final session = await _session();
    final api = _FakeApi()..online = false;
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);
    await sync.start();

    await sync.submit(docId: 99, docName: 'Retired Doc', purpose: 'Work');
    final id = sync.drafts.single.id;

    // The document type was deactivated while the request sat offline.
    api.online = true;
    api.status = 404;
    await sync.syncNow();

    expect(sync.pendingCount, 0);
    expect(sync.failedCount, 1);
    final failed = sync.draftById(id)!;
    expect(failed.state, DraftState.failed);
    expect(failed.statusLabel, 'Not sent');
    expect(failed.error, contains('not available'));

    // A failed draft is not part of the automatic queue.
    final attemptsAfterFailure = api.attempts;
    await sync.syncNow();
    expect(api.attempts, attemptsAfterFailure);

    // Explicit retry puts it back in line and clears the rejection.
    api.status = 201;
    await sync.retryDraft(id);
    expect(sync.drafts, isEmpty);
  });

  test('a duplicate refusal is shown, not saved for later', () async {
    final session = await _session();
    final api = _FakeApi()
      ..status = 409
      ..code = 'request_already_open'
      ..message =
          'You already have an open Barangay Clearance request (BF-2026-000042).';
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);
    await sync.start();

    await expectLater(
      sync.submit(docId: 1, docName: 'Barangay Clearance', purpose: 'Work'),
      throwsA(isA<ApiException>()),
    );
    // A 409 is a rule about the account, not the network: nothing to retry.
    expect(sync.pendingCount, 0);
    expect(sync.failedCount, 0);
  });

  test('the daily cap is shown immediately instead of parked', () async {
    final session = await _session();
    final api = _FakeApi()
      ..status = 429
      ..code = 'daily_request_limit'
      ..message = 'You have submitted 5 requests in the last 24 hours.';
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);
    await sync.start();

    // 429 is normally transient — this cap is not. Without the code check the
    // form would say "saved offline" for a refusal that is not about the
    // connection at all.
    await expectLater(
      sync.submit(docId: 1, docName: 'Clearance', purpose: 'Work'),
      throwsA(isA<ApiException>()),
    );
    expect(sync.pendingCount, 0);
  });

  test('a 401 pauses the queue and keeps every draft', () async {
    final session = await _session();
    final api = _FakeApi()..online = false;
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);
    await sync.start();

    await sync.submit(docId: 1, docName: 'Clearance', purpose: 'Work');
    api.online = true;
    api.status = 401;
    await sync.syncNow();

    expect(sync.needsSignIn, isTrue);
    expect(sync.pendingCount, 1);
    expect(sync.failedCount, 0);
  });

  test('drafts persist across app restarts and keep their token', () async {
    final session = await _session();
    final api = _FakeApi()..online = false;
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);
    await sync.start();

    await sync.submit(docId: 1, docName: 'Clearance', purpose: 'Work');
    final saved = sync.drafts.single;

    final restored = await DraftStore().load();
    expect(restored.single.id, saved.id);
    expect(restored.single.clientToken, saved.clientToken);
    expect(restored.single.purpose, 'Work');
  });

  test('drafts are scoped to the account that created them', () async {
    final session = await _session();
    final api = _FakeApi()..online = false;
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);
    await sync.start();
    await sync.submit(docId: 1, docName: 'Clearance', purpose: 'Work');

    expect(sync.drafts.single.userId, 42);
    // Signing out clears the session, so another account sees nothing.
    await session.signOut();
    expect(sync.drafts, isEmpty);
  });

  testWidgets('the saved-for-later screen flips to sent after a sync',
      (tester) async {
    final session = await _session();
    final api = _FakeApi()..online = false;
    final sync = OfflineSync(session: session, api: () => api);
    addTearDown(sync.dispose);
    await sync.start();

    final outcome = await sync.submit(
      docId: 1,
      docName: 'Clearance',
      purpose: 'Work',
    );
    final draft = outcome.draft!;

    var tracked = -1;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SuccessScreen(
          refNo: draft.localRef,
          queued: true,
          sync: sync,
          draftId: draft.id,
          onNavigate: (v, {docId, requestId, refNo, draftId}) {
            if (requestId != null) tracked = requestId;
          },
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.text('Saved for later!'), findsOneWidget);
    expect(find.text(draft.localRef), findsOneWidget);

    // Wifi comes back while the resident is still on this screen.
    api.online = true;
    await sync.syncNow();
    await tester.pump(const Duration(milliseconds: 800));

    expect(find.text('You’re all set!'), findsOneWidget);
    expect(find.text('BF-2026-000007'), findsOneWidget);
    expect(find.text(draft.localRef), findsNothing);

    // The button now deep-links to the request the draft became.
    final track = find.text('Track my request');
    await tester.ensureVisible(track);
    await tester.tap(track);
    await tester.pump();
    expect(tracked, 7);
  });

  testWidgets('the saved-for-later screen opens the saved request, not the list',
      (tester) async {
    final session = await _session();
    final api = _FakeApi()..online = false;
    final sync = OfflineSync(session: session, api: () => api);
    await sync.start();

    final outcome = await sync.submit(
      docId: 1,
      docName: 'Clearance',
      purpose: 'Work',
    );
    final draft = outcome.draft!;

    var opened = '';
    String? openedDraft;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SuccessScreen(
          refNo: draft.localRef,
          queued: true,
          sync: sync,
          draftId: draft.id,
          onNavigate: (v, {docId, requestId, refNo, draftId}) {
            opened = v;
            openedDraft = draftId;
          },
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 800));

    // Still offline, so the draft only exists on this device.
    final view = find.text('View my request');
    await tester.ensureVisible(view);
    await tester.tap(view);
    await tester.pump();

    expect(opened, 'draft');
    expect(openedDraft, draft.id);
    // The still-queued draft holds a retry timer; stop it before teardown
    // checks for pending timers.
    sync.dispose();
  });
}
