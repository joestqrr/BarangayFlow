// Splash prefetch — while the 4.2 s splash artwork plays, warm the exact
// fetch-cache keys the handoff screen reads on mount, so the resident home
// (or staff overview) lands on live data instead of skeletons.
//
//        Design rules:
// * Fire-and-forget: it must NEVER delay the handoff. The splash keeps its
//   authored duration; if the network is slow the screens simply fall back
//   to their normal loading paths.
// * Invisible: every error is swallowed. [fetch] drops failed entries from
//   the cache automatically, and the handoff screen still does its own
//   fetch with its real error UI — the prefetch only ever helps.
// * Idempotent: requests go through [fetch], which returns in-flight or
//   cached answers, so repeated calls (every session notification) are map
//   lookups, not duplicate HTTP calls.
//
// The keys and query maps here MUST exactly match the ones the screens
// construct — a mismatch would warm a second cache entry instead of the
// one the screen reads.
import 'auth_session.dart';
import 'fetch_cache.dart';

void warmFirstScreen(AuthSession session) {
  if (!session.isSignedIn) return; // The login screen needs no data.
  final api = session.authed();

  if (session.role == 'staff' || session.role == 'admin') {
    // StaffApp: sidebar queue badge + bell dot. Same keys those widgets use.
    fetch('/api/requests?per_page=1&page=1',
            () => api.get('/api/requests', query: {'per_page': '1', 'page': '1'}))
        .catchError((Object _) {});
    fetch('/api/notifications', () => api.get('/api/notifications'))
        .catchError((Object _) {});
    // StaffOverview: its five status counters (including the total), the
    // recent feed, and the report sample page.
    for (final status in const [
      'Submitted',
      'Under Review',
      'Processing',
      'Ready for Pickup',
      null,
    ]) {
      final query = <String, String>{'per_page': '1'};
      if (status != null) query['status'] = status;
      fetch(
        '/api/requests?per_page=1${status == null ? '' : '&status=$status'}',
        () => api.get('/api/requests', query: query),
      ).catchError((Object _) {});
    }
    for (final perPage in const ['5', '100']) {
      fetch('/api/requests?per_page=$perPage',
              () => api.get('/api/requests', query: {'per_page': perPage}))
          .catchError((Object _) {});
    }
  } else {
    // ResidentHome + its unread dot. The catalog is the persisted one so an
    // offline boot keeps its "Request a Document" CTA.
    fetchPersisted('/api/document-types', () => api.get('/api/document-types'))
        .catchError((Object _) {});
    fetch('/api/requests?per_page=5',
            () => api.get('/api/requests', query: {'per_page': '5'}))
        .catchError((Object _) {});
    fetch('/api/notifications', () => api.get('/api/notifications'))
        .catchError((Object _) {});
  }
}
