// Staff shell: sidebar navigation for the signed-in staff/admin account.
// Role routing lives in main.dart — a signed-out user gets the single,
// role-routed login, and only staff/admin accounts ever reach this shell.
import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../api/fetch_cache.dart';
import '../../api/workflow.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/page_through.dart';
import 'staff_catalog.dart';
import 'staff_chrome.dart';
import 'staff_manage.dart';
import 'staff_security.dart';
import 'staff_verifications.dart';
import 'staff_pages.dart';

/// Entry point used by main.dart for staff/admin sessions.
class StaffRoot extends StatelessWidget {
  const StaffRoot({super.key, required this.session});
  final AuthSession session;

  @override
  Widget build(BuildContext context) => StaffApp(session: session);
}

/// Staff navigation: view name plus optional request/resident ids.
typedef StaffNav = void Function(String view, {int? requestId, int? residentId});

class StaffApp extends StatefulWidget {
  const StaffApp({super.key, required this.session});
  final AuthSession session;

  @override
  State<StaffApp> createState() => _StaffAppState();
}

class _StaffAppState extends State<StaffApp> with UnreadDot {
  String view = 'overview';
  int? requestId;
  int? residentId;
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late Future<int> _queueTotal;
  // Where the bell should return to when leaving the inbox.
  String _notifReturn = 'overview';
  // Bumps every time the review header or body changes the request status,
  // so the other side reloads instead of showing a stale Approve button.
  int _reviewTick = 0;

  @override
  ApiClient get unreadApi => widget.session.authed();

  @override
  void initState() {
    super.initState();
    _queueTotal = _loadQueueTotal();
    startUnreadPoll();
  }

  @override
  void dispose() {
    stopUnreadPoll();
    super.dispose();
  }

  Future<int> _loadQueueTotal() async {
    try {
      // Same key the Overview/queue counts use, so the badge and the
      // per-chip totals agree, and both refresh when invalidated.
      final res = await fetch(
        '/api/requests?per_page=1&page=1',
        () => widget.session.authed().get(
          '/api/requests',
          query: {'per_page': '1', 'page': '1'},
        ),
      );
      return ((res['data'] as Map)['total'] as int);
    } catch (_) {
      return 0;
    }
  }

  void go(String v, {int? requestId, int? residentId}) => setState(() {
        view = v;
        this.requestId = requestId;
        this.residentId = residentId;
        _queueTotal = _loadQueueTotal();
      });

  /// Bell navigation: remembers where you were so the inbox back button
  /// returns there instead of stranding you on the overview.
  void goNotif() => setState(() {
        if (view != 'notifications') _notifReturn = view;
        view = 'notifications';
      });

  void _refreshReview() => setState(() {
        _reviewTick++;
        _queueTotal = _loadQueueTotal();
      });

  /// Sub-pages (request review, resident profile, inbox) get the push-style
  /// slide transition. Sidebar section switches stay on the plain
  /// fade-through — sliding between sibling sections felt like the whole
  /// dashboard was scrolling sideways.
  bool get _isSubView =>
      view == 'review' ||
      view == 'resident-detail' ||
      view == 'notifications' ||
      view == 'verifications';

  /// Where the system back gesture goes from [view]. Null for the sidebar
  /// sections, which are top-level — back there leaves the dashboard.
  ///
  /// Every `go()` is a `setState` view switch on one Navigator route, so
  /// without this the browser/Android back button dropped the staff member out
  /// of the dashboard from a request review or a resident profile.
  String? get _backTarget {
    switch (view) {
      case 'review':
        return 'requests';
      case 'resident-detail':
        return 'residents';
      case 'notifications':
        return _notifReturn;
      case 'verifications':
        return 'settings';
    }
    return null;
  }

  void _goAndCloseDrawer(String v) {
    go(v);
    _scaffoldKey.currentState?.closeDrawer();
  }

  String get headerTitle {
    switch (view) {
      case 'requests':
        return 'Requests';
      case 'review':
        return 'Request review';
      case 'residents':
        return 'Residents';
      case 'resident-detail':
        return 'Resident profile';
      case 'documents':
        return 'Document Types';
      case 'reports':
        return 'Reports';
      case 'staff':
        return 'Staff & Roles';
      case 'audit':
        return 'Audit Logs';
      case 'security':
        return 'Security Monitoring';
      case 'settings':
        return 'Settings';
      case 'verifications':
        return 'Identity checks';
      case 'notifications':
        return 'Notifications';
      default:
        return '$_greeting, ${_greetFirstName()}';
    }
  }

  /// Time-of-day greeting — never a fixed "Good morning" at 8 PM.
  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  String get headerSub {
    switch (view) {
      case 'requests':
        return 'Review, process, and track document requests.';
      case 'review':
        return 'Details, attachments, and review actions.';
      case 'residents':
      case 'resident-detail':
        return 'Search resident profiles and view their request history.';
      case 'documents':
        return 'Manage requirements, fees, and processing information.';
      case 'reports':
        return 'Monitor service volume and completion trends.';
      case 'staff':
        return 'Provision staff accounts (admin only).';
      case 'audit':
        return 'Staff decisions and admin changes (admin only).';
      case 'security':
        return 'Read-only activity log, attack flags and blocked networks.';
      case 'settings':
        return 'Your signed-in account.';
      case 'verifications':
        return 'Identity submissions waiting for a decision.';
      case 'notifications':
        return 'Updates for your staff account.';
      default:
        return 'Here\u2019s what\u2019s happening at your barangay today.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = widget.session.authed();
    final isAdmin = widget.session.role == 'admin';
    Widget body;
    switch (view) {
      case 'requests':
        body = StaffRequestsPage(api: api, onNavigate: go);
        break;
      case 'review':
        body = StaffReviewPage(
          api: api,
          requestId: requestId ?? 0,
          onNavigate: go,
          refreshTick: _reviewTick,
        );
        break;
      case 'residents':
        body = ResidentsPage(api: api, onNavigate: go);
        break;
      case 'resident-detail':
        body = ResidentDetailPage(
            api: api, residentId: residentId ?? 0, onNavigate: go);
        break;
      case 'documents':
        // Phase B: the catalog is gated by the two server-granted permissions,
        // not by the role name — an admin without catalog.publish can still
        // read, but the Publish button never renders.
        body = CatalogPage(
          api: api,
          canEdit: widget.session.can('catalog.edit'),
          canPublish: widget.session.can('catalog.publish'),
        );
        break;
      case 'reports':
        body = ReportsPage(api: api);
        break;
      case 'staff':
        body = StaffManagePage(
            api: api,
            isAdmin: isAdmin,
            currentUserId: widget.session.user?['id'] as int?);
        break;
      case 'audit':
        body = AuditPage(api: api, isAdmin: isAdmin);
        break;
      case 'security':
        body = StaffSecurityPage(api: api);
        break;
      case 'settings':
        body = StaffSettings(session: widget.session, onNavigate: go);
        break;
      case 'verifications':
        body = VerificationQueuePage(api: api);
        break;
      case 'notifications':
        body = StaffNotificationsPage(
            api: api, onNavigate: go, onBack: () => go(_notifReturn));
        break;
      default:
        body = StaffOverview(api: api, onNavigate: go);
    }

    final wide = MediaQuery.of(context).size.width > 760;
    Widget sidebar({required ValueChanged<String> onNavigate}) => StaffSidebar(
          active: view,
          onNavigate: onNavigate,
          displayName: _staffName(),
          roleLabel: isAdmin ? 'Administrator' : 'Barangay Staff',
          onSignOut: () => widget.session.signOut(),
          queueTotal: _queueTotal,
        );
    final content = Column(
      children: [
        // Header title/subtitle moves with the page — same motion as the
        // body below (fade-through between sections, slide for sub-pages),
        // no hard cut, no stacked-text overlap.
        PageThrough(
          tag: 'header-$view-${view == 'review' ? requestId : ''}',
          level: _isSubView ? 1 : 0,
          child: KeyedSubtree(
            key: ValueKey('header-$view-${view == 'review' ? requestId : ''}'),
            child: view == 'review'
                ? ReviewHeader(
                    api: api,
                    requestId: requestId ?? 0,
                    refreshTick: _reviewTick,
                    onBack: () => go('requests'),
                    onDone: () => go('requests'),
                    onChanged: _refreshReview,
                  )
                : StaffHeader(
                    title: headerTitle,
                    subtitle: headerSub,
                    barangay: widget.session.barangayName,
                    onMenu: wide
                        ? null
                        : () => _scaffoldKey.currentState?.openDrawer(),
                    onBack: view == 'notifications'
                        ? () => go(_notifReturn)
                        : null,
                    onNotifications: () => goNotif(),
                    hasUnread: hasUnread,
                  ),
          ),
        ),
        Expanded(
          // Page transition: fade-through between sidebar sections,
          // push-style slide into sub-pages (and back out of them). The old
          // page always leaves before the new one appears, so panels and
          // chips never sit overlapped mid-transition.
          child: PageThrough(
            tag: '$view-$requestId-$residentId',
            level: _isSubView ? 1 : 0,
            child: KeyedSubtree(
              key: ValueKey('$view-$requestId-$residentId'),
              child: body,
            ),
          ),
        ),
      ],
    );
    final shell = Row(
      children: [
        if (wide) sidebar(onNavigate: (v) => go(v)),
        Expanded(
          child: Scaffold(
            key: _scaffoldKey,
            // Painted, not transparent: a transparent Scaffold lets the
            // browser's white canvas show through wherever the body is
            // shorter than the window — invisible in light mode, glaring
            // in dark.
            backgroundColor: AppColors.of(context).canvas,
            drawer: wide
                ? null
                : Drawer(
                    child: sidebar(onNavigate: _goAndCloseDrawer),
                  ),
            // Handout page 7: every page after a successful log-in carries the
            // copyright footer.
            body: AppChrome(
              systemName: 'BarangayFlow',
              child: content,
            ),
          ),
        ),
      ],
    );

    return PopScope(
      canPop: _backTarget == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        // The drawer is a modal layer above the page, so back closes it first
        // (it also carries its own local history entry, but a blocking
        // PopScope short-circuits that, so it is handled explicitly).
        if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
          _scaffoldKey.currentState?.closeDrawer();
          return;
        }
        final target = _backTarget;
        if (target != null) go(target);
      },
      child: shell,
    );
  }

  String _staffName() {
    // Prefer the real profile name; staff seed accounts have no profile,
    // so fall back to the email handle ("alex.rivera" -> "Alex Rivera").
    final profileName = widget.session.profile?['full_name'] as String?;
    if (profileName != null && profileName.trim().isNotEmpty) {
      return profileName.trim().split(RegExp(r'\s+')).join(' ');
    }
    final email = widget.session.user?['email'] as String? ?? '';
    if (email.isNotEmpty) {
      final handle = email.split('@').first;
      final parts = handle.split(RegExp(r'[._-]+'));
      return parts
          .map((p) => p.isEmpty ? '' : p[0].toUpperCase() + p.substring(1))
          .join(' ');
    }
    return 'Staff';
  }

  String _greetFirstName() {
    final name = _staffName();
    return name.split(' ').firstWhere((p) => p.isNotEmpty, orElse: () => 'Staff');
  }
}

class ReviewHeader extends StatefulWidget {
  const ReviewHeader({
    required this.api,
    required this.requestId,
    required this.onBack,
    required this.onDone,
    this.refreshTick = 0,
    this.onChanged,
  });
  final ApiClient api;
  final int requestId;
  final VoidCallback onBack;
  final VoidCallback onDone;
  final int refreshTick;
  final VoidCallback? onChanged;

  @override
  State<ReviewHeader> createState() => ReviewHeaderState();
}

/// Phase C: the review actions come from the request payload's
/// `allowed_transitions`, which the server computes from the barangay's own
/// workflow configuration. The client keeps no copy of the transition map —
/// a disabled transition simply has no entry, so it has no button.
class ReviewHeaderState extends State<ReviewHeader> {
  String ref = '';
  String doc = '';
  String status = '';
  String statusLabel = '';
  List<WorkflowTransition> _allowed = const [];
  bool _approving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant ReviewHeader old) {
    super.didUpdateWidget(old);
    // Same widget reused for another request, or the body changed the
    // status via its own dialog — reload so the chip + button never go stale.
    if (old.requestId != widget.requestId ||
        old.refreshTick != widget.refreshTick) {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final res = await widget.api.get('/api/requests/${widget.requestId}');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (mounted) {
        setState(() {
          ref = '${data['reference_number']}';
          doc = '${data['document_type']}';
          status = '${data['status']}';
          statusLabel = statusLabelOf(data);
          _allowed = [
            for (final raw in (data['allowed_transitions'] as List? ?? const []))
              if (WorkflowTransition.fromJson(raw) != null)
                WorkflowTransition.fromJson(raw)!,
          ];
        });
      }
    } catch (_) {}
  }

  /// Primary happy-path button: the furthest forward step the server allows.
  /// Secondary / destructive steps live in More.
  WorkflowTransition? get _primary {
    for (final target in const [
      'Under Review',
      'Processing',
      'Ready for Pickup',
      'Completed',
    ]) {
      for (final t in _allowed) {
        if (t.status == target) return t;
      }
    }
    return null;
  }

  String get _primaryLabel {
    final target = _primary;
    if (target == null) return 'Approve';
    switch (target.status) {
      case 'Under Review':
        return status == 'Submitted' ? 'Start review' : 'Accept resubmission';
      case 'Processing':
        return 'Approve for processing';
      case 'Ready for Pickup':
      case 'Completed':
        return 'Mark ${target.label.toLowerCase()}';
      default:
        return 'Move to ${target.label}';
    }
  }

  IconData get _primaryIcon {
    switch (_primary?.status) {
      case 'Under Review':
        return Icons.play_arrow;
      case 'Processing':
        return Icons.verified_outlined;
      case 'Ready for Pickup':
        return Icons.inventory_2_outlined;
      case 'Completed':
        return Icons.check_circle_outlined;
      default:
        return Icons.play_arrow;
    }
  }

  /// Secondary steps for the More overflow menu.
  List<WorkflowTransition> get _moreTargets =>
      _allowed.where((t) => t.status != _primary?.status).toList();

  /// Full review action with the same dialogs the body used to have:
  /// remarks when the server says the move needs them, pickup instructions
  /// for Ready for Pickup.
  Future<void> _act(WorkflowTransition target) async {
    final remarksCtl = TextEditingController();
    final pickupCtl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final needsRemarks = target.requiresRemarks;
        final needsPickup = target.status == 'Ready for Pickup';
        String? error;
        return StatefulBuilder(
          builder: (ctx, setDlg) => AlertDialog(
            title: Text('Move to ${target.label}?'),
            content: SizedBox(
              width: 380,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: remarksCtl,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: needsRemarks
                          ? 'Remarks (required)'
                          : 'Remarks (optional)',
                      errorText:
                          error != null && needsRemarks ? 'Remarks are required.' : null,
                      hintText: target.status == 'Needs Correction'
                          ? 'What must the resident fix?'
                          : target.status == 'Rejected'
                              ? 'Reason for rejection'
                              : 'Optional note for the record',
                    ),
                  ),
                  if (needsPickup) ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: pickupCtl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: 'Pickup instructions (required)',
                        errorText: error != null && needsPickup
                            ? 'Pickup instructions are required.'
                            : null,
                        hintText: 'Where, when, and what to bring',
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel')),
              FilledButton(
                onPressed: () {
                  final okRemarks =
                      !needsRemarks || remarksCtl.text.trim().isNotEmpty;
                  final okPickup =
                      !needsPickup || pickupCtl.text.trim().isNotEmpty;
                  if (!okRemarks || !okPickup) {
                    setDlg(() => error = 'missing');
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: Text('Move to ${target.label}'),
              ),
            ],
          ),
        );
      },
    );
    if (confirmed != true || !mounted) return;
    if (mounted) {
      setState(() {
        _approving = true;
      });
    }
    try {
      final payload = <String, dynamic>{'status': target.status};
      if (remarksCtl.text.trim().isNotEmpty) {
        payload['remarks'] = remarksCtl.text.trim();
      }
      if (target.status == 'Ready for Pickup') {
        payload['pickup_instructions'] = pickupCtl.text.trim();
      }
      await widget.api.patch('/api/requests/${widget.requestId}/status', payload);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content:
                  Text('Request moved to ${target.label.toLowerCase()}')),
        );
        // Status changed, so every cached queue count, list, and detail
        // for requests is stale — including this page's own entries.
        invalidateApiCache('/api/requests');
        await _load();
        // Tell the body + queue to reload too, and stay on this page so
        // staff can continue without re-opening.
        widget.onChanged?.call();
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
      invalidateApiCache('/api/requests');
      await _load();
    } finally {
      if (mounted) {
        setState(() {
          _approving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    // .staff-header.review-header — min-height 92, back-heading + actions.
    return Container(
      constraints: const BoxConstraints(minHeight: 92),
      padding: EdgeInsets.symmetric(
          horizontal: staffGutter(context), vertical: 22),
      color: c.scrim,
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Back',
            child: GestureDetector(
              onTap: widget.onBack,
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: c.fieldBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.arrow_back, size: 22, color: c.iconBtnFg),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('REQUEST ${ref.isEmpty ? '…' : ref}'.toUpperCase(),
                          style: TextStyle(
                              fontSize: AppTokens.fsEyebrow,
                              fontWeight: FontWeight.w700,
                              color: c.primary,
                              letterSpacing: 0.96)),
                      Padding(
                        padding: EdgeInsets.only(top: 3),
                        child: Text(doc.isEmpty ? 'Loading…' : doc,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.36)),
                      ),
                    ],
                  ),
                ),
                if (status.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  ApiStatusChip(status, label: statusLabel),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (_moreTargets.isNotEmpty)
            PopupMenuButton<WorkflowTransition>(
              tooltip: 'More review actions',
              offset: const Offset(0, 48),
              onSelected: _act,
              itemBuilder: (_) => [
                for (final t in _moreTargets)
                  PopupMenuItem<WorkflowTransition>(
                    value: t,
                    child: Row(
                      children: [
                        Icon(
                          t.status == 'Needs Correction'
                              ? Icons.rate_review_outlined
                              : t.status == 'Rejected'
                                  ? Icons.block_outlined
                                  : t.status == 'Cancelled'
                                      ? Icons.cancel_outlined
                                      : Icons.arrow_forward,
                          size: 18,
                          color: t.status == 'Rejected'
                              ? c.red
                              : c.primary,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          t.status == 'Needs Correction'
                              ? 'Request correction'
                              : t.status == 'Rejected'
                                  ? 'Reject request'
                                  : t.status == 'Cancelled'
                                      ? 'Cancel request'
                                      : t.label,
                          style: TextStyle(
                            fontSize: AppTokens.fsSmall,
                            fontWeight: FontWeight.w600,
                            color: t.status == 'Rejected'
                                ? c.red
                                : c.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              child: Container(
                constraints: const BoxConstraints(minHeight: 42),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius:
                      BorderRadius.circular(AppTokens.radiusBtn),
                  border: Border.all(color: c.border),
                  boxShadow: AppTokens.shadowSm,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.more_horiz,
                        size: 18, color: c.iconBtnFg),
                    SizedBox(width: 7),
                    Text('More',
                        style: TextStyle(
                          fontSize: AppTokens.fsSmall,
                          fontWeight: FontWeight.w700,
                          color: c.iconBtnFg,
                          height: 1.2,
                        )),
                  ],
                ),
              ),
            ),
          if (_primary != null) ...[
            const SizedBox(width: 8),
            _approving
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child:
                        CircularProgressIndicator(strokeWidth: 2.5))
                : FlowButton(
                    label: _primaryLabel,
                    icon: _primaryIcon,
                    onTap: () => _act(_primary!),
                  ),
          ],
        ],
      ),
    );
  }
}
