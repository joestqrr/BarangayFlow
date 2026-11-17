// Resident Home — live API.
// welcome hero + single request CTA + recent requests + assistance card.
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../api/fetch_cache.dart';
import '../../api/verification.dart';
import '../../api/workflow.dart';
import '../../offline/offline_sync.dart';
import '../../offline/request_draft.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/figma_motion.dart';
import '../../widgets/phone_shell.dart';
import '../../widgets/pull_refresh.dart';
import '../../widgets/verification_banner.dart';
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

  /// Pull-to-refresh for the fixed (never-scrolling) Home layout — same
  /// contract as the lists' pull: bust the page cache, fire the LOUD reload
  /// (shimmer + entrance replay), and stay pending until the data lands so
  /// the indicator reports the real wait.
  Future<void> _pullRefresh() async {
    // A pull is an explicit "ask the server again". Without the bust the
    // page cache answers with the data already on screen in a microtask, so
    // the reload — and the indicator reporting it — would be over before the
    // first frame.
    invalidateApiCache('/api/requests');
    invalidateApiCache('/api/document-types');
    // Block body, not `=>`: an arrow returns the assignment's value (a
    // Future), and setState rejects a callback that returns one.
    setState(() {
      _future = _load();
    });
    try {
      await _future;
    } catch (_) {
      // The error branch renders the failure; the pull just ends.
    }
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
    // Phase D: best effort. A failed verification fetch must not blank a
    // signed-in resident's home screen — the banner simply does not appear and
    // the server still refuses the submission if it should.
    VerificationSummary? verification;
    try {
      verification = await VerificationApi(widget.api).load();
    } catch (_) {
      verification = _shown?.verification;
    }
    final recent = items.take(3).toList();
    return _HomeData(types, recent, verification);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MobileHeader(
            onNotifications: () => widget.onNavigate('notifications'),
            hasUnread: hasUnread,
            barangay: widget.session.barangayName),
        Expanded(
          // Same indicator as My Requests: Material's, brand-tinted. It needs
          // an overscrollable viewport, so the fixed body is wrapped in a
          // scroll view pinned to exactly the viewport height — the drag is
          // reported, but there is nothing to scroll (maxScrollExtent 0).
          child: LayoutBuilder(
            builder: (context, box) => BrandRefreshIndicator(
              onRefresh: _pullRefresh,
              child: SingleChildScrollView(
                // Clamping, not bouncing: the body must not visibly move.
                physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics()),
                child: FutureBuilder<_HomeData>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.data != null) _shown = snap.data;
                    if (snap.connectionState != ConnectionState.done) {
                      return const Padding(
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
                      return Padding(
                        padding: const EdgeInsets.all(20),
                        child: LoadError(
                          message: message,
                          onRetry: () => setState(() {
                            _future = _load();
                          }),
                        ),
                      );
                    }
                    return _content(snap.data!, box.maxHeight);
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// [viewport] is the height of the body area, measured outside the pull
  /// scroll view — the fit math needs a bounded number, and inside the
  /// scroll view every height is unbounded.
  Widget _content(_HomeData data, double viewport) {
    // The document picker is opened from callbacks, not from a widget subtree,
    // so the latest gate travels through this field rather than a parameter.
    _verification = data.verification;
    final firstName = widget.session.displayName.split(' ').firstWhere(
          (p) => p.isNotEmpty,
          orElse: () => widget.session.displayName,
        );
    // Queued drafts lead the list — they are the most recent thing the
    // resident did, and the only rows that need their attention.
    final recent = _withDrafts(data.recent);
    // Usable content height, excluding this body's 14px top/bottom pad.
    final h = viewport - 28;
    // Fit-without-scroll math: the hero, CTA, and heading are fixed
    // blocks; the recent list takes whatever height is left. On short
    // viewports we first drop the assistance card, then shrink the hero,
    // so the whole page lands on one screen — the body never scrolls.
    //
    // Every budget below was measured at 1.0x copy, so they scale with
    // the resident's text-size step: at XL the same rows would clip
    // their own text. Gaps stay fixed (spacing isn't type), and when
    // even the compact arrangement can't fit, `fits` falls back to
    // scrolling rather than clipping.
    final t = MediaQuery.textScalerOf(context).scale(13) / 13;
    final verification = data.verification;
    // A banner only earns layout budget when it has something to say: a
    // barangay that collects nothing shows nothing.
    final showBanner = verification != null &&
        !_bannerHidden &&
        (verification.required || verification.status != 'not_required');
    final bannerH = 92.0 * t;
    final ctaH = 74.0 * t;
    final headingH = 52.0 * t;
    final assistH = 72.0 * t;
    const gap = 12.0;
    final cards = recent.isEmpty ? 1 : recent.length;
    // Empty-state card is taller than a row (icon + two lines + CTA +
    // padding); per-card rows need ~64 to stay legible. The empty card cannot
    // compress, so its budget has to be an upper bound or the Column inside
    // it overflows — 152 predated the "Request your first document" button
    // and the card measures 183 at 1.0x. Scaling that stays safe at every
    // step because the card's fixed parts (padding, icon, button chrome) grow
    // slower than `t`.
    final recentMin = recent.isEmpty ? 183.0 * t : cards * 64.0 * t;
    final recentCap = recent.isEmpty ? 183.0 * t : cards * 84.0 * t;
    double fixed(double hero, bool assist) =>
        hero +
        gap +
        (showBanner ? bannerH + gap : 0) +
        ctaH +
        16 +
        headingH +
        8 +
        (assist ? gap + assistH : 0);
    var heroH = 148.0 * t;
    var showAssist = true;
    if (fixed(148.0 * t, true) + recentMin > h) showAssist = false;
    if (fixed(148.0 * t, false) + recentMin > h) heroH = 126 * t;
    if (fixed(126 * t, false) + recentMin > h) heroH = 108 * t;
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
        if (showBanner) ...[
          SoftRise(
            delay: 30.ms,
            child: VerificationBanner(
              summary: verification,
              dismissible: !verification.blocksRequests,
              onDismiss: () => setState(() => _bannerHidden = true),
              onTap: () => widget.onNavigate('verification'),
            ),
          ),
          const SizedBox(height: 12),
        ],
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
    final body = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
          child: column,
        ),
      ),
    );
    // `fits` pins the body to exactly the viewport height so the pull scroll
    // view has zero scroll extent: the drag is reported, the page never
    // moves. When it can't fit, the body is left at its natural height and
    // that same scroll view does the scrolling.
    return fits ? SizedBox(height: viewport, child: body) : body;
  }

  Widget _hero(double height, String firstName) {
    final c = AppColors.of(context);
    // The variant thresholds below are design-space numbers (measured at
    // 1.0x copy), so the scaled pixel height is converted back before
    // comparing — otherwise XL would read as "the tall hero" and pick the
    // wrong variant while its text still needs the compact one.
    final t = MediaQuery.textScalerOf(context).scale(13) / 13;
    final designH = height / t;
    // Card height is a *type* budget: it shrinks with small text and on short
    // viewports, while the artwork is a fixed 105x108 design block. Hand the
    // artwork the room it actually has so it scales down instead of being
    // sliced by the ClipRRect below — at Small the hero is 133px, i.e. 97px
    // of content for a 108px artwork.
    const padV = 18.0;
    final artH = height - padV * 2;
    return Container(
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [c.welcomeFrom, c.welcomeTo],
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
              padding: const EdgeInsets.fromLTRB(20, padV, 20, padV),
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
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.0,
                            color: c.onBrand,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 5),
                        // The deepest compact hero drops the tagline so the
                        // larger type still fits without overflow.
                        if (designH >= 126)
                          Text(
                            'What document do you need today?',
                            maxLines: designH >= 148 ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: AppTokens.fsSmall,
                              height: 1.45,
                              color: c.onBrand.withValues(alpha: 0.75),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  HeroVisual(height: artH),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cta(List<Map<String, dynamic>> types) {
    final c = AppColors.of(context);
    return Pressable(
      onTap: () => _showDocPicker(types),
      child: Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: c.borderSoft),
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
                // primaryFill keeps the white glyph legible in dark mode.
                color: c.primaryFill,
                borderRadius: BorderRadius.circular(15),
              ),
              // Rounded-stroke plus glyph — the default Icons.add has sharp
              // flat ends that read harsh against the soft chip.
              child: Icon(Icons.add_rounded, color: c.onBrand, size: 26),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Request a Document',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: AppTokens.fsBody,
                          fontWeight: FontWeight.w800,
                          color: c.ink)),
                  SizedBox(height: 2),
                  Text('Start a new barangay request',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: AppTokens.fsSmall, color: c.muted, height: 1.5)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: c.muted, size: 22),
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
    final c = AppColors.of(context);
    // Row height is type-driven (two lines + padding), so it follows the
    // resident's text-size step — a 62px row would clip at Large/XL.
    final t = MediaQuery.textScalerOf(context).scale(13) / 13;
    if (recent.isEmpty) {
      return Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.all(17),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: c.borderSoft),
          boxShadow: AppTokens.shadowSm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.description_outlined, color: c.muted, size: 26),
            const SizedBox(height: 8),
            Text(EmptyCopy.nothingYet,
                style: TextStyle(
                    fontSize: AppTokens.fsSmall,
                    fontWeight: FontWeight.w700,
                    color: c.ink)),
            const SizedBox(height: 2),
            Text('Your recent documents will appear here.',
                style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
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
              height: 62 * t,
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
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(15),
      // Tonal chip fill, not the elevated card recipe. On Home the white
      // surface + shadow is the *button* language (recent request rows, the
      // new-request CTA), and this panel is a static note — it was reading as
      // a tappable row sitting in the same column. `chipBg` is the same fill
      // the Requests filter pills use when unselected, so the panel now reads
      // as chrome. The hairline stays: in light mode `chipBg` (#ECEAE6) only
      // clears the #F6F5F1 canvas by 1.05:1 and would otherwise disappear;
      // the border gives it an edge without adding elevation. No shadow, in
      // either palette, so it never lifts off the page like a card.
      decoration: BoxDecoration(
        color: c.chipBg,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: c.borderSoft),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.help, color: c.primary, size: 22),
          SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Need assistance?',
                    style: TextStyle(
                        fontSize: AppTokens.fsSmall,
                        fontWeight: FontWeight.w700,
                        color: c.ink)),
                SizedBox(height: 2),
                // Tightened from "Our barangay desk is open …": that copy ran
                // a few px past the line and left "PM." orphaned on its own
                // row at 390px.
                Text('Our desk is open Mon–Fri, 8 AM–5 PM.',
                    style: TextStyle(
                        fontSize: AppTokens.fsSmall, color: c.muted, height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _recentCard(Map<String, dynamic> r) {
    final c = AppColors.of(context);
    final draftId = r['draft_id'] as String?;
    final id = (r['id'] as num?)?.toInt();
    final ref = '${r['reference_number'] ?? ''}';
    final date = (r['date_display'] as String?) ??
        _formatDate('${r['created_at'] ?? r['updated_at'] ?? ''}');
    final sub = [ref, date].where((s) => s.isNotEmpty).join('  •  ');
    // Widths of the row's fixed items — everything the status chip must
    // leave room for. Kept next to the Row below so the two stay in sync.
    const chevGap = 4.0;
    const chevW = 20.0;
    // At large text the chevron costs 24px that the document name needs
    // more than the affordance is worth — the whole card is tappable, and
    // the status chip already says the row goes somewhere. Dropping it
    // keeps "Barangay Clearance" and the full reference number legible
    // instead of ellipsising both to "Barangay Clea… / BF-2026-0000…".
    // The leading tile sheds a few pixels for the same reason: at XL the
    // document type is spelled out in words right beside it, so the glyph
    // is decoration competing with the label.
    final t = MediaQuery.textScalerOf(context).scale(13) / 13;
    final compact = t >= 1.15;
    final iconW = compact ? 36.0 : 40.0;
    final iconGap = compact ? 9.0 : 12.0;
    final chipGap = compact ? 6.0 : 8.0;
    final showChevron = !compact;
    final trailing = showChevron ? chevGap + chevW : 0.0;
    return Pressable(
      onTap: () => draftId != null
          ? widget.onNavigate('draft', draftId: draftId)
          : widget.onNavigate('detail', requestId: id ?? 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: c.borderSoft),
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
            final chipMax = (box.maxWidth - iconW - iconGap - chipGap - trailing)
                .clamp(0.0, double.infinity);
            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: iconW,
                  height: iconW,
                  decoration: BoxDecoration(
                    color: draftId != null ? c.orangeSoft : c.primarySoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                      draftId != null
                          ? Icons.cloud_upload_outlined
                          : Icons.description_outlined,
                      color: draftId != null ? c.orange : c.primary,
                      size: compact ? 18 : 20),
                ),
                SizedBox(width: iconGap),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${r['document_type']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: AppTokens.fsSmall,
                              fontWeight: FontWeight.w700,
                              color: c.ink)),
                      if (sub.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(sub,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: AppTokens.fsMeta, color: c.muted)),
                      ],
                    ],
                  ),
                ),
                SizedBox(width: chipGap),
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: chipMax),
                  child: ApiStatusChip('${r['status']}', label: statusLabelOf(r)),
                ),
                if (showChevron) ...[
                  const SizedBox(width: chevGap),
                  Icon(Icons.chevron_right, color: c.muted, size: chevW),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  void _showDocPicker(List<Map<String, dynamic>> types) {
    final c = AppColors.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: c.surface,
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
                    color: c.border,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SectionHeading(
                title: 'Choose a document',
                subtitle: 'Select what you need to request',
              ),
              if (types.isEmpty)
                Text('No document types available right now.',
                    style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted))
              else
                for (int i = 0; i < types.length; i++) _docOption(types[i], i),
            ],
          ),
        ),
      ),
    );
  }

  /// Latest `GET /api/verification/me`, mirrored into the service tap gate.
  VerificationSummary? _verification;

  /// Verified residents may hide the banner for this session; the field is
  /// reset when they re-open the app, and a gated account cannot hide it.
  bool _bannerHidden = false;

  static const _icons = [Icons.verified_user_outlined, Icons.home_work_outlined, Icons.volunteer_activism_outlined];

  Widget _docOption(Map<String, dynamic> doc, int index) {
    final c = AppColors.of(context);
    final icon = _icons[index % _icons.length];
    final Color iconBg;
    final Color iconFg;
    switch (index % 3) {
      case 1:
        iconBg = c.accentSoft;
        iconFg = c.accent;
        break;
      case 2:
        iconBg = c.greenSoft;
        iconFg = c.green;
        break;
      default:
        iconBg = c.primarySoft;
        iconFg = c.primary;
    }
    final hint = (doc['description'] as String?)?.trim();
    return Pressable(
      onTap: () {
        final gate = _verification;
        if (gate != null && gate.blocksRequests) {
          // Mirrors the server's gate: no point opening a form the submission
          // will refuse. The refusal itself is still server-side.
          Navigator.pop(context);
          widget.onNavigate('verification');
          return;
        }
        Navigator.pop(context);
        widget.onNavigate('requirements', docId: doc['id'] as int);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 11),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: c.borderSoft),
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
                      style: TextStyle(fontSize: AppTokens.fsBody, fontWeight: FontWeight.w700, color: c.ink)),
                  if (hint != null && hint.isNotEmpty)
                    Text(hint,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted, height: 1.5)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: c.muted),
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

  /// Full month, day, and year for the recent-card subtitle. The chip now
  /// hugs the card's right edge (LayoutBuilder cap in [_recentCard]), so
  /// the text line owns all the freed width and the full date fits — the
  /// mid-year "Oct 28, 20…" chop only happened while the chip was parked
  /// mid-card. Detail screens and the timeline also show full dates.
  String _formatStamp(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  String _formatDate(String iso) {
    final d = parseServerStamp(iso);
    if (d == null) return '';
    return _formatStamp(d);
  }
}

class _HomeData {
  _HomeData(this.types, this.recent, this.verification);
  final List<Map<String, dynamic>> types;
  final List<Map<String, dynamic>> recent;

  /// Null while the call is failing or the account is not a resident.
  final VerificationSummary? verification;
}
