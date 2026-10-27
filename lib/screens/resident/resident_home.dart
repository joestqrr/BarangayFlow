// Resident Home — live API.
// welcome hero + single request CTA + recent requests + assistance card.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../api/fetch_cache.dart';
import '../../offline/offline_sync.dart';
import '../../offline/request_draft.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/figma_motion.dart';
import '../../widgets/phone_shell.dart';
import 'resident_app.dart';

class ResidentHome extends StatefulWidget {
  const ResidentHome({
    super.key,
    required this.session,
    required this.api,
    required this.onNavigate,
    required this.sync,
  });
  final AuthSession session;
  final ApiClient api;
  final ResidentNav onNavigate;
  final OfflineSync sync;

  @override
  State<ResidentHome> createState() => _ResidentHomeState();
}

class _ResidentHomeState extends State<ResidentHome>
    with UnreadDot, LiveRefresh {
  late Future<_HomeData> _future;

  /// True while a pull-to-refresh reload is in flight — drives the
  /// floating spinner under the header.
  bool _pullBusy = false;

  /// What home last rendered, tracked by the builder — see the requests
  /// list screen for why the poll compares instead of always swapping.
  _HomeData? _shown;

  @override
  ApiClient get unreadApi => widget.api;

  @override
  List<String> get livePrefixes => const ['/api/requests'];

  @override
  void onLiveRefresh() => _refreshQuiet();

  Future<void> _refreshQuiet() async {
    try {
      final next = await _load();
      if (!mounted) return;
      if (_shown != null && _sameHome(_shown!, next)) return;
      setState(() {
        _future = Future.value(next);
      });
    } catch (_) {
      // Keep the current feed.
    }
  }

  bool _sameHome(_HomeData a, _HomeData b) =>
      jsonEquals(a.types, b.types) && jsonEquals(a.recent, b.recent);

  /// Pull-to-refresh for the fixed (never-scrolling) Home layout. Fires
  /// the LOUD reload — shimmer + entrance replay — same contract as the
  /// lists' RefreshIndicator, never the quiet live-poll.
  void _pullRefresh() {
    if (_pullBusy) return;
    setState(() {
      _pullBusy = true;
      _future = _load().whenComplete(() {
        if (mounted) setState(() => _pullBusy = false);
      });
    });
  }

  /// Time-of-day greeting — never a fixed "Good morning" at 8 PM.
  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
    startUnreadPoll();
    startLiveRefresh();
  }

  @override
  void dispose() {
    stopUnreadPoll();
    stopLiveRefresh();
    super.dispose();
  }

  Future<_HomeData> _load() async {
    // The catalog is snapshotted to disk, so offline Home can still offer
    // "Request a Document" instead of a dead error screen.
    final typesRes = await fetchPersisted('/api/document-types',
            () => widget.api.get('/api/document-types')) as Map<String, dynamic>;
    final types = List<Map<String, dynamic>>.from(typesRes['data'] as List);
    var items = <Map<String, dynamic>>[];
    try {
      final reqRes = await fetch('/api/requests?per_page=5',
              () => widget.api.get('/api/requests', query: {'per_page': '5'}))
          as Map<String, dynamic>;
      items = List<Map<String, dynamic>>.from((reqRes['data'] as Map)['items'] as List);
    } catch (_) {
      // First load while offline: show the catalog plus any queued drafts.
      // A *live poll* failure rethrows so the last good feed stays on screen
      // instead of being replaced by an empty list.
      if (_shown != null) rethrow;
    }
    final recent = items.take(3).toList();
    return _HomeData(types, recent);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MobileHeader(
            onNotifications: () => widget.onNavigate('notifications'),
            hasUnread: hasUnread),
        Expanded(
          child: FutureBuilder<_HomeData>(
            future: _future,
            builder: (context, snap) {
              if (snap.data != null) _shown = snap.data;
              if (snap.connectionState != ConnectionState.done) {
                return const SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(18, 20, 18, 32),
                  child: Column(
                    children: [
                      ShimmerCard(height: 148, radius: 28),
                      SizedBox(height: 16),
                      ShimmerCard(height: 72, radius: 20),
                      SizedBox(height: 11),
                      ShimmerCard(height: 76, radius: 20),
                      SizedBox(height: 11),
                      ShimmerCard(height: 76, radius: 20),
                    ],
                  ),
                );
              }
              if (snap.hasError || !snap.hasData) {
                final message = snap.error is ApiException
                    ? (snap.error as ApiException).message
                    : 'Could not load. Check the API connection.';
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: LoadError(
                    message: message,
                    onRetry: () => setState(() {
                      _future = _load();
                    }),
                  ),
                );
              }
              return _PullRefresher(
                onRefresh: _pullRefresh,
                refreshing: _pullBusy,
                child: _content(snap.data!),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _content(_HomeData data) {
    final firstName = widget.session.displayName.split(' ').firstWhere(
          (p) => p.isNotEmpty,
          orElse: () => widget.session.displayName,
        );
    // Queued drafts lead the list — they are the most recent thing the
    // resident did, and the only rows that need their attention.
    final recent = _withDrafts(data.recent);
    return LayoutBuilder(
      builder: (context, c) {
        // Usable content height, excluding this body's 14px top/bottom pad.
        final h = c.maxHeight - 28;
        // Fit-without-scroll math: the hero, CTA, and heading are fixed
        // blocks; the recent list takes whatever height is left. On short
        // viewports we first drop the assistance card, then shrink the hero,
        // so the whole page lands on one screen — the body never scrolls.
        const ctaH = 74.0;
        const headingH = 52.0;
        const assistH = 72.0;
        const gap = 12.0;
        final cards = recent.isEmpty ? 1 : recent.length;
        // Empty-state card is taller than a row (icon + two lines + CTA +
        // padding); per-card rows need ~64 to stay legible. The empty card's
        // budget grew with the type-scale pass (12px subtitle) and again with
        // the "Request your first document" CTA added in the empty-state pass.
        final recentMin = recent.isEmpty ? 152.0 : cards * 64.0;
        final recentCap = recent.isEmpty ? 152.0 : cards * 84.0;
        double fixed(double hero, bool assist) =>
            hero + gap + ctaH + 16 + headingH + 8 + (assist ? gap + assistH : 0);
        var heroH = 148.0;
        var showAssist = true;
        if (fixed(148, true) + recentMin > h) showAssist = false;
        if (fixed(148, false) + recentMin > h) heroH = 126;
        if (fixed(126, false) + recentMin > h) heroH = 108;
        // If even the most compact arrangement can't fit (very short window,
        // e.g. a landscape phone), fall back to scrolling rather than
        // overflowing — a fixed layout is impossible at that height.
        final fits = fixed(heroH, showAssist) + recentMin <= h;
        final column = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: fits ? MainAxisSize.max : MainAxisSize.min,
          children: [
            SoftRise(child: _hero(heroH, firstName)),
            const SizedBox(height: 12),
            SoftRise(delay: 60.ms, child: _cta(data.types)),
            const SizedBox(height: 16),
            SoftRise(delay: 100.ms, child: _heading()),
            const SizedBox(height: 8),
            if (fits)
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  // Cards never stretch into a wall of empty space on a tall
                  // screen — the list tops out at a natural height and the
                  // assistance card stays pinned to the bottom.
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: recentCap),
                    child: _recentList(recent,
                        flex: true, onStartRequest: () => _showDocPicker(data.types)),
                  ),
                ),
              )
            else
              _recentList(recent,
                  flex: false, onStartRequest: () => _showDocPicker(data.types)),
            if (showAssist) ...[
              const SizedBox(height: 12),
              SoftRise(delay: 220.ms, child: _assistance()),
            ],
          ],
        );
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
              child: fits ? column : SingleChildScrollView(child: column),
            ),
          ),
        );
      },
    );
  }

  Widget _hero(double height, String firstName) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTokens.welcomeFrom, AppTokens.welcomeTo],
          stops: [0.0, 1.0],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0xA6312E81),
            blurRadius: 40,
            offset: Offset(0, 20),
            spreadRadius: -20,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        child: Stack(
          children: [
            // Corner light — anchored to the card's own top-right corner so
            // its arc bleeds off the edge, not to the padded content box.
            const Positioned(
              right: -58,
              top: -58,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0x14FFFFFF),
                ),
                child: SizedBox(width: 130, height: 130),
              ),
            ),
            // The content keeps its own padding so the corner light above can
            // still reach the card edge.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Eyebrow(_greeting, light: true),
                        const SizedBox(height: 5),
                        Text(
                          'Hi, $firstName',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.0,
                            color: Colors.white,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 5),
                        // The deepest compact hero drops the tagline so the
                        // larger type still fits without overflow.
                        if (height >= 126)
                          Text(
                            'What document do you need today?',
                            maxLines: height >= 148 ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppTokens.fsSmall,
                              height: 1.45,
                              color: Colors.white.withValues(alpha: 0.75),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const HeroVisual(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cta(List<Map<String, dynamic>> types) {
    return Pressable(
      onTap: () => _showDocPicker(types),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: const Color(0xCCE8E7E2)),
          boxShadow: AppTokens.shadowSm,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                // Solid brand chip — the CTA should read as THE primary
                // action; orange stays reserved for pending/sync states.
                color: AppTokens.primary,
                borderRadius: BorderRadius.circular(15),
              ),
              // Rounded-stroke plus glyph — the default Icons.add has sharp
              // flat ends that read harsh against the soft chip.
              child: const Icon(Icons.add_rounded, color: Colors.white, size: 26),
            ),
            const SizedBox(width: 13),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Request a Document',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: AppTokens.fsBody,
                          fontWeight: FontWeight.w800,
                          color: AppTokens.ink)),
                  SizedBox(height: 2),
                  Text('Start a new barangay request',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: AppTokens.fsSmall, color: AppTokens.muted, height: 1.5)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: AppTokens.muted, size: 22),
          ],
        ),
      ),
    );
  }

  Widget _heading() {
    return SectionHeading(
      title: 'Recent requests',
      subtitle: 'Track your latest documents',
      action: FigmaTextButton(
        label: 'View all',
        onTap: () => widget.onNavigate('requests'),
      ),
    );
  }

  Widget _recentList(List<Map<String, dynamic>> recent,
      {required bool flex, VoidCallback? onStartRequest}) {
    if (recent.isEmpty) {
      return Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: const Color(0xCCE8E7E2)),
          boxShadow: AppTokens.shadowSm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.description_outlined, color: AppTokens.muted, size: 26),
            const SizedBox(height: 8),
            const Text('No requests yet.',
                style: TextStyle(
                    fontSize: AppTokens.fsSmall,
                    fontWeight: FontWeight.w700,
                    color: AppTokens.ink)),
            const SizedBox(height: 2),
            const Text('Your recent documents will appear here.',
                style: TextStyle(fontSize: AppTokens.fsSmall, color: AppTokens.muted)),
            // A first-run resident gets the same picker the big CTA opens —
            // an empty list should lead somewhere, not dead-end.
            FigmaTextButton(
              label: 'Request your first document',
              onTap: onStartRequest,
            ),
          ],
        ),
      );
    }
    return Column(
      mainAxisSize: flex ? MainAxisSize.max : MainAxisSize.min,
      children: [
        for (int i = 0; i < recent.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          if (flex)
            Expanded(
              child: SoftRise(
                delay: Duration(milliseconds: 140 + i * 60),
                child: _recentCard(recent[i]),
              ),
            )
          else
            SizedBox(
              height: 62,
              child: SoftRise(
                delay: Duration(milliseconds: 140 + i * 60),
                child: _recentCard(recent[i]),
              ),
            ),
        ],
      ],
    );
  }

  Widget _assistance() {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: AppTokens.fieldBg,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.help, color: AppTokens.primary, size: 22),
          SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Need assistance?',
                    style: TextStyle(
                        fontSize: AppTokens.fsSmall,
                        fontWeight: FontWeight.w700,
                        color: AppTokens.ink)),
                SizedBox(height: 2),
                Text('Our barangay desk is open Mon–Fri, 8 AM–5 PM.',
                    style: TextStyle(
                        fontSize: AppTokens.fsSmall, color: AppTokens.muted, height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _recentCard(Map<String, dynamic> r) {
    final draftId = r['draft_id'] as String?;
    final id = (r['id'] as num?)?.toInt();
    final ref = '${r['reference_number'] ?? ''}';
    final date = (r['date_display'] as String?) ??
        _formatDate('${r['created_at'] ?? r['updated_at'] ?? ''}');
    final sub = [ref, date].where((s) => s.isNotEmpty).join('  •  ');
    // Widths of the row's fixed items — everything the status chip must
    // leave room for. Kept next to the Row below so the two stay in sync.
    const iconW = 40.0;
    const iconGap = 12.0;
    const chipGap = 8.0;
    const chevGap = 4.0;
    const chevW = 20.0;
    return Pressable(
      onTap: () => draftId != null
          ? widget.onNavigate('draft', draftId: draftId)
          : widget.onNavigate('detail', requestId: id ?? 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: const Color(0xCCE8E7E2)),
          boxShadow: AppTokens.shadowSm,
        ),
        // LayoutBuilder, not a bare Row: the chip's width budget depends on
        // the card's own width. A Flexible chip (the old fix) carries flex 1
        // and competes with the Expanded text — on wide cards it was
        // allocated half the free space, parked mid-card, and the unused
        // share sat dead past the chevron. Capping the chip instead keeps
        // it flush right at natural size, and it only ellipsizes (its own
        // text is Flexible) when the card is genuinely too narrow — which
        // 320px tests exercise because the test font renders ~2x wider
        // than Roboto.
        child: LayoutBuilder(
          builder: (context, box) {
            final chipMax = (box.maxWidth - iconW - iconGap - chipGap - chevGap - chevW)
                .clamp(0.0, double.infinity);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: iconW,
                  height: 40,
                  decoration: BoxDecoration(
                    color: draftId != null ? AppTokens.orangeSoft : AppTokens.primarySoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                      draftId != null
                          ? Icons.cloud_upload_outlined
                          : Icons.description_outlined,
                      color: draftId != null ? AppTokens.orange : AppTokens.primary,
                      size: 20),
                ),
                const SizedBox(width: iconGap),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${r['document_type']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: AppTokens.fsSmall,
                              fontWeight: FontWeight.w700,
                              color: AppTokens.ink)),
                      if (sub.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: AppTokens.fsMeta, color: AppTokens.muted)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: chipGap),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: chipMax),
                  child: ApiStatusChip('${r['status']}'),
                ),
                const SizedBox(width: chevGap),
                const Icon(Icons.chevron_right, color: AppTokens.muted, size: chevW),
              ],
            );
          },
        ),
      ),
    );
  }

  void _showDocPicker(List<Map<String, dynamic>> types) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      // Wide windows get a centered sheet instead of a full-bleed strip.
      constraints: const BoxConstraints(maxWidth: 520),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: AppTokens.border,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SectionHeading(
                title: 'Choose a document',
                subtitle: 'Select what you need to request',
              ),
              if (types.isEmpty)
                const Text('No document types available right now.',
                    style: TextStyle(fontSize: AppTokens.fsSmall, color: AppTokens.muted))
              else
                for (int i = 0; i < types.length; i++) _docOption(types[i], i),
            ],
          ),
        ),
      ),
    );
  }

  static const _icons = [Icons.verified_user_outlined, Icons.home_work_outlined, Icons.volunteer_activism_outlined];

  Widget _docOption(Map<String, dynamic> doc, int index) {
    final icon = _icons[index % _icons.length];
    final Color iconBg;
    final Color iconFg;
    switch (index % 3) {
      case 1:
        iconBg = AppTokens.accentSoft;
        iconFg = AppTokens.accent;
        break;
      case 2:
        iconBg = AppTokens.greenSoft;
        iconFg = AppTokens.green;
        break;
      default:
        iconBg = AppTokens.primarySoft;
        iconFg = AppTokens.primary;
    }
    final hint = (doc['description'] as String?)?.trim();
    return Pressable(
      onTap: () {
        Navigator.pop(context);
        widget.onNavigate('requirements', docId: doc['id'] as int);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 11),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: const Color(0xCCE8E7E2)),
          boxShadow: AppTokens.shadowSm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(15)),
              child: Icon(icon, color: iconFg, size: 22),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${doc['name']}',
                      style: const TextStyle(fontSize: AppTokens.fsBody, fontWeight: FontWeight.w700, color: AppTokens.ink)),
                  if (hint != null && hint.isNotEmpty)
                    Text(hint,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: AppTokens.fsSmall, color: AppTokens.muted, height: 1.5)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 20, color: AppTokens.muted),
          ],
        ),
      ),
    );
  }

  /// Server rows plus this account's queued drafts, newest first, capped at
  /// the three Home can show. Drafts use the same row shape with a
  /// `draft_id` marker so the card knows where to navigate.
  List<Map<String, dynamic>> _withDrafts(List<Map<String, dynamic>> recent) {
    final rows = <Map<String, dynamic>>[
      for (final d in widget.sync.drafts.take(3)) _draftRow(d),
      ...recent,
    ];
    return rows.take(3).toList();
  }

  Map<String, dynamic> _draftRow(RequestDraft d) => {
        'draft_id': d.id,
        'id': null,
        'document_type': d.docName,
        'reference_number': d.localRef,
        'status': d.statusLabel,
        // Device drafts are already local — format the DateTime directly so
        // the stamp is not re-read as a server (naive-UTC) value.
        'date_display': _formatStamp(d.createdAt),
        'created_at': d.createdAt.toIso8601String(),
      };

  /// Month + day for the recent-card subtitle. The subtitle shares one
  /// line with the reference number and the status chip, so the full
  /// "Oct 28, 2026" was getting chopped mid-year ("Oct 28, 20…") on phone
  /// widths — which reads as a rendering bug, not a truncation. The year
  /// is appended only when it isn't the current one; detail screens and
  /// the timeline still show full dates.
  String _formatStamp(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final monthDay = '${months[d.month - 1]} ${d.day}';
    return d.year == DateTime.now().year ? monthDay : '$monthDay, ${d.year}';
  }

  String _formatDate(String iso) {
    final d = parseServerStamp(iso);
    if (d == null) return '';
    return _formatStamp(d);
  }
}

class _HomeData {
  _HomeData(this.types, this.recent);
  final List<Map<String, dynamic>> types;
  final List<Map<String, dynamic>> recent;
}

/// Edge-pull refresh for a layout that must never scroll.
///
/// [RefreshIndicator] needs an overscrollable viewport, and Home's
/// fit-without-scroll contract forbids one (resident_home_layout_test
/// asserts no scroll view in the settled body) — so the gesture is
/// detected here instead: a steady downward drag of ~64px triggers
/// [onRefresh] and floats a small spinner below the header until
/// [refreshing] clears.
class _PullRefresher extends StatefulWidget {
  const _PullRefresher({
    required this.onRefresh,
    required this.refreshing,
    required this.child,
  });
  final VoidCallback onRefresh;
  final bool refreshing;
  final Widget child;
  @override
  State<_PullRefresher> createState() => _PullRefresherState();
}

class _PullRefresherState extends State<_PullRefresher> {
  static const _trigger = 64.0;
  double _drag = 0;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // Opaque so drags that start in the gaps between cards still land
      // here; taps are unaffected (inner tap recognizers win the arena).
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: widget.refreshing ? null : (_) => _drag = 0,
      onVerticalDragUpdate: widget.refreshing
          ? null
          : (d) {
              // Downward travel only — a pull, not a swipe in any direction.
              if (d.delta.dy <= 0) return;
              _drag += d.delta.dy;
              if (_drag >= _trigger) {
                _drag = 0;
                HapticFeedback.mediumImpact();
                widget.onRefresh();
              }
            },
      onVerticalDragEnd: (_) => _drag = 0,
      onVerticalDragCancel: () => _drag = 0,
      child: Stack(
        children: [
          widget.child,
          // Floats under the header; positioned, so it never shifts the
          // fixed layout while it fades in or out.
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: widget.refreshing
                      ? Container(
                          key: const ValueKey('pull-spinner'),
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: AppTokens.border),
                            boxShadow: AppTokens.shadowSm,
                          ),
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: CircularProgressIndicator(
                                strokeWidth: 2.2, color: AppTokens.primary),
                          ),
                        )
                      : const SizedBox.shrink(key: ValueKey('pull-idle')),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
