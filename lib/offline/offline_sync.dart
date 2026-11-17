// Offline outbox: submit a request now, or park it until the API is reachable.
//
// The server is still the only source of truth. This class only delays *sends*:
// a draft lives on the device until a POST succeeds, then it disappears and the
// real request (with its BF- reference) takes its place in the lists.
//
// Retry triggers, deliberately with no connectivity plugin:
//   - the moment a draft is queued
//   - a 15s timer while anything is queued
//   - app resume (ResidentApp calls [syncNow])
//   - pull/retry actions in the UI
//
// Because every attempt carries [RequestDraft.clientToken], a retry after a
// lost response is safe — the backend returns the existing request instead of
// creating a duplicate.
import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/auth_session.dart';
import '../api/fetch_cache.dart';
import 'draft_store.dart';
import 'request_draft.dart';

/// Result of a resident's Submit tap: either a real server request, or a
/// draft parked in the outbox.
class SubmitOutcome {
  const SubmitOutcome.submitted(this.request) : draft = null;
  const SubmitOutcome.queued(this.draft) : request = null;

  final Map<String, dynamic>? request;
  final RequestDraft? draft;

  bool get isQueued => draft != null;
}

class OfflineSync extends ChangeNotifier {
  OfflineSync({
    required AuthSession session,
    DraftStore? store,
    ApiClient Function()? api,
  })
      // Named parameters cannot start with `_`, so an initializing formal
      // is impossible here.
      // ignore: prefer_initializing_formals
      : _session = session,
        _store = store ?? DraftStore(),
        _apiFactory = api ?? session.authed;

  static const retryDelay = Duration(seconds: 15);
  static const _requestTimeout = Duration(seconds: 20);

  /// Refusals no amount of waiting on the network will change: the resident
  /// already has an open request, or is at a cap. Parking one of these in the
  /// outbox would show "saved offline" for a rule that is about their account,
  /// and a queued draft would retry for hours against a 409. Surface it now.
  static const _hardStopCodes = {
    'request_already_open',
    'too_many_open_requests',
    'daily_request_limit',
  };

  bool _isHardStop(ApiException e) => _hardStopCodes.contains(e.code);

  /// How long a failed attempt counts as "known offline". Long enough to keep
  /// an honest offline submit instant, short enough that a returning
  /// connection is retried on the next tap instead of waiting out the timer.
  static const _offlineTrust = Duration(seconds: 30);

  final AuthSession _session;
  final DraftStore _store;

  /// Builds the client used for submissions. Injectable so tests can run the
  /// outbox without a server (and without the real network stack).
  final ApiClient Function() _apiFactory;

  List<RequestDraft> _drafts = const [];

  /// Server requests created by this session's syncs, keyed by draft id.
  /// Handed to the queued success screen so it can swap its DRAFT- label for
  /// the real BF- reference the moment the send succeeds. Bounded: it is a
  /// one-screen hand-off, not a history.
  final Map<String, Map<String, dynamic>> _synced = {};

  bool _loaded = false;
  bool _syncing = false;
  bool _needsSignIn = false;
  bool _disposed = false;
  String? _lastError;
  DateTime? _failedAt;
  Timer? _retryTimer;

  bool get loaded => _loaded;
  bool get isSyncing => _syncing;
  bool get needsSignIn => _needsSignIn;
  String? get lastError => _lastError;

  /// No successful call since the last failed one.
  bool get isOffline {
    final at = _failedAt;
    return at != null && DateTime.now().difference(at) < _offlineTrust;
  }

  int get _userId => (_session.user?['id'] as num?)?.toInt() ?? 0;

  /// This account's drafts, newest first. Another account on the same device
  /// never sees them, and they survive sign-out.
  List<RequestDraft> get drafts {
    final uid = _userId;
    final mine = _drafts.where((d) => d.userId == uid).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return mine;
  }

  int get pendingCount => drafts.where((d) => d.state == DraftState.queued).length;
  int get failedCount => drafts.where((d) => d.state == DraftState.failed).length;
  bool get hasDrafts => drafts.isNotEmpty;

  /// One draft by local id (this account only), or null when it was already
  /// synced or deleted.
  RequestDraft? draftById(String id) {
    for (final d in drafts) {
      if (d.id == id) return d;
    }
    return null;
  }

  /// The server request a draft became, once this session sent it.
  Map<String, dynamic>? syncedRequestFor(String draftId) => _synced[draftId];

  /// Reads the outbox and tries an immediate sync for anything left over from
  /// a previous run (the app may have been closed while offline).
  Future<void> start() async {
    _drafts = await _store.load();
    _loaded = true;
    _notify();
    if (pendingCount > 0) unawaited(syncNow());
  }

  /// Submit online, or queue on a transport failure.
  ///
  /// Validation/auth errors are rethrown so the form can show the server's
  /// message — only "couldn't reach the server" becomes a draft.
  Future<SubmitOutcome> submit({
    required int docId,
    required String docName,
    required String purpose,
    String? requestType,
    Map<String, dynamic> formData = const {},
  }) async {
    final draftId = RequestDraft.newId();

    Future<SubmitOutcome> park() async {
      final draft = await _enqueue(
        id: draftId,
        docId: docId,
        docName: docName,
        purpose: purpose,
        requestType: requestType,
        formData: formData,
      );
      return SubmitOutcome.queued(draft);
    }

    if (!_session.isSignedIn) {
      throw ApiException('Please sign in again to submit this request.', 401);
    }

    // Known-offline within the trust window: don't make the resident wait on
    // a socket that just failed.
    final at = _failedAt;
    if (at != null && DateTime.now().difference(at) < _offlineTrust) {
      return park();
    }

    try {
      // One id up front: the same token is used for this online attempt and,
      // if its response is lost, for the draft it becomes. That is what makes
      // the eventual retry return this request instead of creating a twin.
      final res = await _apiFactory().post('/api/requests', {
        'document_type_id': docId,
        'purpose': purpose,
        if (requestType != null && requestType.isNotEmpty)
          'request_type': requestType,
        if (formData.isNotEmpty) 'form_data': formData,
        'client_token': 'draft-$draftId',
      }).timeout(_requestTimeout);
      _failedAt = null;
      _lastError = null;
      _needsSignIn = false;
      invalidateApiCache('/api/requests');
      _notify();
      return SubmitOutcome.submitted(
        Map<String, dynamic>.from(res['data'] as Map),
      );
    } on ApiException catch (e) {
      if (!_isTransient(e) || _isHardStop(e)) rethrow;
      _failedAt = DateTime.now();
      _lastError = e.message;
      return park();
    } catch (_) {
      _failedAt = DateTime.now();
      _lastError = 'No connection.';
      return park();
    }
  }

  /// Flush queued drafts in order. Returns how many reached the server.
  Future<int> syncNow() async {
    if (_syncing || !_session.isSignedIn) return 0;
    _retryTimer?.cancel();
    _retryTimer = null;

    final queued = drafts.where((d) => d.state == DraftState.queued).toList();
    if (queued.isEmpty) {
      _notify();
      return 0;
    }

    _syncing = true;
    _needsSignIn = false;
    _notify();

    var sent = 0;
    try {
      for (final draft in queued) {
        try {
          final res = await _apiFactory()
              .post('/api/requests', draft.toRequestJson())
              .timeout(_requestTimeout);
          final data = res is Map ? res['data'] : null;
          if (data is Map) {
            _synced[draft.id] = Map<String, dynamic>.from(data);
            if (_synced.length > 10) _synced.remove(_synced.keys.first);
          }
          _drafts = _drafts.where((d) => d.id != draft.id).toList();
          await _store.save(_drafts);
          invalidateApiCache('/api/requests');
          _failedAt = null;
          _lastError = null;
          sent++;
          _notify();
        } on ApiException catch (e) {
          if (e.status == 401) {
            // Session expired while offline: keep every draft, ask them to
            // sign in again. Never discard their work over an expired token.
            _needsSignIn = true;
            _lastError = 'Your session expired. Sign in again to send this request.';
            break;
          }
          if (_isTransient(e) && !_isHardStop(e)) {
            _failedAt = DateTime.now();
            _lastError = e.message;
            _scheduleRetry();
            break;
          }
          // Server rejected this draft (inactive document type, validation).
          // Park it as failed and move on — silent infinite retries would
          // never fix it.
          _replace(draft.copyWith(state: DraftState.failed, error: e.message));
          await _store.save(_drafts);
          _notify();
        } catch (_) {
          _failedAt = DateTime.now();
          _lastError = 'No connection.';
          _scheduleRetry();
          break;
        }
      }
    } finally {
      _syncing = false;
      _notify();
    }
    return sent;
  }

  /// Put a failed draft back in line and try again immediately.
  Future<void> retryDraft(String id) async {
    RequestDraft? current;
    for (final d in _drafts) {
      if (d.id == id) {
        current = d;
        break;
      }
    }
    if (current == null) return;
    _replace(current.copyWith(state: DraftState.queued, clearError: true));
    await _store.save(_drafts);
    _failedAt = null;
    _notify();
    await syncNow();
  }

  /// Discard a draft the resident no longer wants. It never reached the
  /// server, so there is nothing to cancel there.
  Future<void> deleteDraft(String id) async {
    _drafts = _drafts.where((d) => d.id != id).toList();
    await _store.save(_drafts);
    if (pendingCount == 0) {
      _retryTimer?.cancel();
      _retryTimer = null;
    }
    _notify();
  }

  Future<RequestDraft> _enqueue({
    String? id,
    required int docId,
    required String docName,
    required String purpose,
    String? requestType,
    Map<String, dynamic> formData = const {},
  }) async {
    final draft = RequestDraft(
      id: id ?? RequestDraft.newId(),
      userId: _userId,
      docId: docId,
      docName: docName.trim().isEmpty ? 'Document' : docName,
      purpose: purpose,
      requestType: requestType,
      formData: formData,
      createdAt: DateTime.now(),
    );
    _drafts = [..._drafts, draft];
    await _store.save(_drafts);
    _notify();
    _scheduleRetry();
    return draft;
  }

  void _replace(RequestDraft draft) {
    _drafts = [
      for (final d in _drafts) if (d.id == draft.id) draft else d,
    ];
  }

  void _scheduleRetry() {
    _retryTimer?.cancel();
    _retryTimer = Timer(retryDelay, () {
      _retryTimer = null;
      unawaited(syncNow());
    });
  }

  bool _isTransient(ApiException e) =>
      e.status >= 500 || e.status == 408 || e.status == 429;

  /// A sync can still be in flight when the resident signs out (which
  /// disposes the shell), so never notify a dead notifier.
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _retryTimer?.cancel();
    _retryTimer = null;
    super.dispose();
  }
}
