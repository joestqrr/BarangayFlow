// Resident shell: switches views inside PhoneShell, backed by the live API.
// Navigation carries optional doc/request ids for detail flows.
import 'package:flutter/material.dart';

import '../../api/auth_session.dart';
import '../../offline/offline_sync.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/page_through.dart';
import '../../widgets/phone_shell.dart';
import '../../widgets/sync_banner.dart';
import 'secure_auth.dart';
import 'resident_flow.dart';
import 'resident_home.dart';
import 'verification_screen.dart';
import 'resident_lists.dart';
import 'settings_screen.dart';

/// Resident navigation: view name plus optional doc/request ids.
typedef ResidentNav = void Function(
  String view, {
  int? docId,
  int? requestId,
  String? refNo,
  String? draftId,
});

class ResidentRoot extends StatelessWidget {
  const ResidentRoot({super.key, required this.session});
  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: session,
      builder: (_, child) {
        if (!session.loaded) {
          return const PhoneShell(
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (!session.isSignedIn) {
          return SecureAuthGate(session: session);
        }
        return ResidentApp(session: session);
      },
    );
  }
}

class ResidentApp extends StatefulWidget {
  const ResidentApp({super.key, required this.session});
  final AuthSession session;

  @override
  State<ResidentApp> createState() => _ResidentAppState();
}

class _ResidentAppState extends State<ResidentApp> with WidgetsBindingObserver {
  String view = 'home';
  int? docId;
  int? requestId;
  String? refNo;
  String? draftId;

  /// The offline outbox. Owned by the signed-in shell so a draft survives
  /// navigation, and disposed on sign-out with the rest of the session.
  late final OfflineSync sync;

  /// View the notifications bell was opened from, so the inbox back button
  /// returns there (Home or My Requests) instead of always to Home.
  String _notifReturn = 'home';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    sync = OfflineSync(session: widget.session);
    // Restores drafts saved by a previous run and flushes any that are due.
    sync.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    sync.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Returning to the app is the strongest "connection may be back" signal
    // we have without a connectivity plugin.
    if (state == AppLifecycleState.resumed) sync.syncNow();
  }

  void go(String v, {int? docId, int? requestId, String? refNo, String? draftId}) {
    setState(() {
      if (v == 'notifications' && view != 'notifications') _notifReturn = view;
      view = v;
      this.docId = docId;
      this.requestId = requestId;
      this.refNo = refNo;
      this.draftId = draftId;
    });
  }

  String get nav {
    if (view == 'requests' || view == 'detail' || view == 'draft') return 'requests';
    if (view == 'profile') return 'profile';
    // The inbox is reached from Home or My Requests — keep the tab that
    // opened it lit rather than always snapping the highlight to Home.
    if (view == 'notifications') {
      return _notifReturn == 'requests' ? 'requests' : 'home';
    }
    return 'home';
  }

  /// Only the three top-level tabs carry the bottom navigation. Every flow
  /// that opens a document (requirements → form → receipt, request details,
  /// saved drafts, notifications) is a focused sub-page with its own back
  /// affordance — the nav bar would sit under the sticky action buttons.
  bool get _showsBottomNav =>
      view == 'home' || view == 'requests' || view == 'profile';

  /// Sub-pages (details, requirements form, inbox, queued/success receipts)
  /// get the push-style slide transition. The three bottom-nav tabs stay on
  /// the plain fade-through — sliding between tabs felt like the whole app
  /// was scrolling sideways.
  bool get _isSubView =>
      view != 'home' && view != 'requests' && view != 'profile';

  /// Where the Android back gesture goes from [view]. Null means "nowhere
  /// left to go".
  ///
  /// All navigation here is a `setState` view switch on a single Navigator
  /// route, so without this the system back button finished the activity from
  /// *any* sub-page instead of stepping back one screen — and took a
  /// half-filled request form with it.
  String? get _backTarget {
    switch (view) {
      case 'detail':
      case 'draft':
      case 'success':
      case 'queued':
        return 'requests';
      case 'notifications':
        return _notifReturn;
      case 'settings':
        return 'profile';
      case 'verification':
      case 'requirements':
        return 'home';
      // A non-start tab steps back to the start tab, per Material's bottom-nav
      // convention, so back is never a surprise exit.
      case 'requests':
      case 'profile':
        return 'home';
    }
    return null;
  }

  /// Whether this shell should swallow the system back gesture.
  ///
  /// `form` is deliberately excluded: [RequestFormScreen] installs its own
  /// PopScope because it has to confirm before discarding typed answers. Two
  /// blocking PopScopes on one route both fire, so the shell stays out of it
  /// and lets the form's own guard run alone.
  bool get _interceptsBack => view != 'form' && _backTarget != null;

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final api = session.authed();
    // Rebuilds the shell when a draft is queued, synced, or rejected, so the
    // banner and every list showing drafts stay in step.
    return AnimatedBuilder(
      animation: sync,
      builder: (context, _) {
        Widget body;
        switch (view) {
          case 'requirements':
            body = RequirementsScreen(
              api: api,
              docId: docId ?? 0,
              onNavigate: go,
            );
            break;
          case 'form':
            body = RequestFormScreen(
              api: api,
              docId: docId ?? 0,
              onNavigate: go,
              sync: sync,
            );
            break;
          case 'success':
            body = SuccessScreen(refNo: refNo ?? '', requestId: requestId, onNavigate: go);
            break;
          case 'queued':
            body = SuccessScreen(
              refNo: refNo ?? '',
              requestId: null,
              onNavigate: go,
              queued: true,
              sync: sync,
              draftId: draftId,
            );
            break;
          case 'requests':
            body = RequestListScreen(
              api: api,
              onNavigate: go,
              sync: sync,
              barangay: session.barangayName,
            );
            break;
          case 'detail':
            body = RequestDetailScreen(api: api, requestId: requestId ?? 0, onNavigate: go);
            break;
          case 'draft':
            body = PendingRequestScreen(
              sync: sync,
              draftId: draftId ?? '',
              onNavigate: go,
            );
            break;
          case 'notifications':
            body = NotificationsScreen(
              api: api,
              onNavigate: go,
              onBack: () => go(_notifReturn),
            );
            break;
          case 'verification':
            body = VerificationScreen(
              api: api,
              onBack: () => go('home'),
              onChanged: () => go('home'),
            );
            break;
          case 'settings':
            body = SettingsScreen(onBack: () => go('profile'));
            break;
          case 'profile':
            body = ProfileScreen(session: session, onNavigate: go);
            break;
          default:
            body = ResidentHome(
              session: session,
              api: api,
              onNavigate: go,
              sync: sync,
            );
        }
        return PopScope(
          canPop: !_interceptsBack,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            final target = _backTarget;
            if (target != null) go(target);
          },
          child: AppChrome(
            systemName: 'BarangayFlow',
            child: PhoneShell(
              bottomNav: _showsBottomNav
                  ? ResidentBottomNav(active: nav, onNavigate: (k) {
                      if (k == 'home') go('home');
                      if (k == 'requests') go('requests');
                      if (k == 'profile') go('profile');
                    })
                  : null,
              // The offline banner sits above every view so a queued request is
              // never invisible while the resident moves around the app.
              child: Column(
                children: [
                  Expanded(
                    // Page transition: fade-through between the three tabs,
                    // push-style slide into sub-pages (and back out of them).
                    // The old page always leaves before the new one appears, so
                    // pills/chips can't sit overlapped mid-transition.
                    child: PageThrough(
                      tag: '$view-$docId-$requestId-$refNo-$draftId',
                      level: _isSubView ? 1 : 0,
                      child: KeyedSubtree(
                        key: ValueKey('$view-$docId-$requestId-$refNo-$draftId'),
                        child: body,
                      ),
                    ),
                  ),
                  // The offline banner sits above the bottom navigation so a
                  // queued request is never invisible while the resident moves
                  // around the app, and never fights the blurred page headers.
                  SyncBanner(sync: sync, onOpen: () => go('requests')),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
