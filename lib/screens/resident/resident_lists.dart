// My Requests + Detail + Notifications + Profile — live API, exact Figma v2.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../api/contact_number.dart';
import '../../api/document_schema.dart';
import '../../api/fetch_cache.dart';
import '../../api/file_download.dart';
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
import '../../widgets/status_timeline.dart';
import 'resident_app.dart';

// ── Request list ──────────────────────────────────────────
class RequestListScreen extends StatefulWidget {
  const RequestListScreen({
    super.key,
    required this.api,
    required this.onNavigate,
    required this.sync,
    this.barangay,
  });
  final ApiClient api;
  final ResidentNav onNavigate;
  final OfflineSync sync;

  /// Shown under the title so the resident knows which barangay the list
  /// belongs to (their account only ever has one).
  final String? barangay;

  @override
  State<RequestListScreen> createState() => _RequestListScreenState();
}

class _RequestListScreenState extends State<RequestListScreen>
    with UnreadDot, LiveRefresh {
  String filter = 'All';
  String search = '';
  int page = 1;

  /// Labels learned from the rows on screen (Phase C). Filter chips print
  /// these; the values sent to the API stay canonical keys.
  StatusLabels labels = StatusLabels();

  /// Fixed page size: enough cards to fill a phone without forcing a long
  /// scroll, and few enough that the pager stays one thumb-tap away.
  static const _perPage = 10;

  final searchCtl = TextEditingController();
  final scrollCtl = ScrollController();
  late Future<_Page> _future;

  /// What the list last rendered, tracked by the builder. The live poll
  /// compares against it so an unchanged response costs no rebuild.
  _Page? _shown;

  @override
  ApiClient get unreadApi => widget.api;

  @override
  List<String> get livePrefixes => const ['/api/requests'];

  @override
  void onLiveRefresh() => _refreshQuiet();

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
    searchCtl.dispose();
    scrollCtl.dispose();
    super.dispose();
  }

  /// Whether any chip/search is narrowing the list — drives the empty state
  /// so a filtered miss never reads as "you have no requests at all".
  bool get _hasActiveFilters => filter != 'All' || search.isNotEmpty;

  /// Cache key covers every input that changes the result, so filter and
  /// search results are cached separately from the default list.
  String _cacheKey() {
    final params = <String>['per_page=$_perPage', 'page=$page'];
    if (filter != 'All') params.add('status=$filter');
    if (search.isNotEmpty) params.add('search=$search');
    return '/api/requests?${params.join('&')}';
  }

  Future<_Page> _load() async {
    final requested = page;
    final query = <String, String>{
      'per_page': '$_perPage',
      'page': '$requested',
    };
    if (filter != 'All') query['status'] = filter;
    if (search.isNotEmpty) query['search'] = search;
    final res = await fetch(_cacheKey(), () => widget.api.get('/api/requests', query: query));
    final data = Map<String, dynamic>.from(res['data'] as Map);
    final items = List<Map<String, dynamic>>.from(data['items'] as List);
    final pages = data['pages'] as int? ?? 1;
    final serverPage = data['page'] as int? ?? requested;
    // The page we asked for can stop existing (its only row left the queue):
    // the server answers "page 2 of 1" with no items and the pager — which only
    // draws when pages > 1 — disappears, stranding the resident on an empty
    // screen that tells them to go back a page. Ask for page one instead.
    if (items.isEmpty && requested > 1 && serverPage > pages) {
      page = 1;
      return _load();
    }
    // Phase C: labels come from the rows themselves; a status that has not
    // appeared yet keeps its canonical name.
    labels = labels.mergedWith(StatusLabels.fromItems(items));
    return _Page(
      items,
      data['total'] as int? ?? items.length,
      pages,
      serverPage,
    );
  }

  /// One tap out of any filtered/searched miss — every narrowing input at once,
  /// so the resident never has to work out which chip or query emptied the list.
  void _clearFilters() {
    searchCtl.clear();
    setState(() {
      filter = 'All';
      search = '';
      page = 1;
    });
    _reload();
  }

  void _reload() => setState(() {
        _future = _load();
      });

  /// Jump to another page and put the list back at the top — otherwise the
  /// resident lands mid-page after tapping Next at the bottom.
  void _goTo(int next) {
    if (next == page) return;
    setState(() => page = next);
    _reload();
    if (scrollCtl.hasClients) {
      scrollCtl.animateTo(
        0,
        duration: const Duration(milliseconds: 260),
        curve: AppTokens.ease,
      );
    }
  }

  /// Live-tick reload: re-fetch behind the current UI and rebuild only when
  /// the result actually differs. Swapping the future unconditionally would
  /// flash the skeleton and replay every card's entrance animation a few
  /// times a minute; unchanged polls must be invisible.
  Future<void> _refreshQuiet() async {
    try {
      final next = await _load();
      if (!mounted) return;
      if (_shown != null && _same(_shown!, next)) return;
      setState(() {
        _future = Future.value(next);
      });
    } catch (_) {
      // The screen keeps showing what it already has.
    }
  }

  bool _same(_Page a, _Page b) =>
      a.total == b.total &&
      a.page == b.page &&
      a.pages == b.pages &&
      jsonEquals(a.items, b.items);

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      children: [
        MobileHeader(
            title: 'My Requests',
            barangay: widget.barangay,
            onNotifications: () => widget.onNavigate('notifications'),
            hasUnread: hasUnread),
        Expanded(
          // Pull-to-refresh fires the LOUD reload (skeleton + entrance
          // replay), never the quiet live-poll — an explicit pull should
          // feel explicit. Awaiting the new future keeps the spinner up
          // until the data actually lands.
          child: BrandRefreshIndicator(
            onRefresh: () async {
              // Explicit pull = ask the server again; _reload alone would be
              // answered from the page cache and the indicator would flash
              // for a single frame.
              invalidateApiCache('/api/requests');
              _reload();
              await _future;
            },
            child: SingleChildScrollView(
              // Always scrollable so a short list still overscrolls and
              // can trigger the pull gesture.
              physics: const AlwaysScrollableScrollPhysics(),
              controller: scrollCtl,
              // 14 matches the Home hero's top spacing; the 6px saved is fed
              // back below the filter chips so only search + chips move.
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 32),
            child: Column(
              children: [
                FigmaSearchField(
                  controller: searchCtl,
                  hint: 'Search reference number',
                  minWidth: 0,
                  onSubmitted: (v) {
                    setState(() {
                      search = v.trim();
                      page = 1;
                    });
                    _reload();
                  },
                  // Backspacing to empty drops the applied query too: the
                  // field only *applies* on submit, so without this an emptied
                  // box would keep showing the old search's results.
                  onChanged: (v) {
                    if (v.isNotEmpty || search.isEmpty) return;
                    setState(() {
                      search = '';
                      page = 1;
                    });
                    _reload();
                  },
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in _filters)
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              filter = f;
                              // A narrower list almost always has fewer pages;
                              // never strand the resident on page 4 of 1.
                              page = 1;
                            });
                            _reload();
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            curve: AppTokens.ease,
                            margin: const EdgeInsets.only(right: 7),
                            // Filter pills are tap targets too — keep the
                            // pill itself at least 44px tall.
                            constraints:
                                const BoxConstraints(minHeight: 44),
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 13, vertical: 8),
                            decoration: BoxDecoration(
                              // primaryFill: the lit pill carries white text,
                              // and dark mode's primary is too light for it.
                              color: filter == f ? c.primaryFill : c.chipBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                                f == 'All' ? 'All' : labels.label(f),
                                style: TextStyle(
                                    fontSize: AppTokens.fsMeta,
                                    color: filter == f ? c.onBrand : c.muted,
                                    fontWeight: FontWeight.w700)),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                // Drafts are not in the server list yet, so they render above
                // it and stay visible even when the fetch fails.
                _draftCards(),
                FutureBuilder<_Page>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.data != null) _shown = snap.data;
                    if (snap.connectionState != ConnectionState.done) {
                      return const Column(
                        children: [
                          ShimmerCard(height: 120, radius: 20),
                          SizedBox(height: 11),
                          ShimmerCard(height: 120, radius: 20),
                          SizedBox(height: 11),
                          ShimmerCard(height: 120, radius: 20),
                        ],
                      );
                    }
                    if (snap.hasError) {
                      if (_showsDrafts && widget.sync.hasDrafts) {
                        return const _OfflineNote();
                      }
                      return LoadError(message: 'Could not load requests.', onRetry: _reload);
                    }
                    final data = snap.data!;
                    final items = data.items;
                    if (items.isEmpty && data.page == 1) {
                      if (_showsDrafts && widget.sync.hasDrafts) {
                        return const SizedBox.shrink();
                      }
                      return EmptyState(
                        icon: _hasActiveFilters
                            ? Icons.search_off_outlined
                            : Icons.description_outlined,
                        // Same two sentences the staff queue uses for the same
                        // two situations (see [EmptyCopy]).
                        text: _hasActiveFilters
                            ? EmptyCopy.noMatch
                            : EmptyCopy.nothingYet,
                        // A filtered miss offers the way OUT of the filter, not
                        // a CTA that would ignore it — and never nothing at all,
                        // which left the resident with a dead end.
                        action: _hasActiveFilters
                            ? FigmaTextButton(
                                label: EmptyCopy.clearSearchAndFilters,
                                onTap: _clearFilters,
                              )
                            : FigmaTextButton(
                                label: 'Request your first document',
                                onTap: () => widget.onNavigate('home'),
                              ),
                      );
                    }
                    return Column(
                      children: [
                        if (items.isEmpty)
                          EmptyState(
                            icon: Icons.inbox_outlined,
                            text: EmptyCopy.emptyPage,
                            // Belt and braces alongside the page healing in
                            // [_load]: never print "go back a page" without
                            // giving them one.
                            action: data.pages > 1
                                ? FigmaTextButton(
                                    label: 'Back to first page',
                                    onTap: () => _goTo(1),
                                  )
                                : null,
                          )
                        else
                          for (int i = 0; i < items.length; i++)
                            SoftRise(
                                delay: Duration(milliseconds: i * 60),
                                child: _card(items[i])),
                        if (data.pages > 1) _pager(data),
                      ],
                    );
                  },
                ),
              ],
            ),
          ), // SingleChildScrollView
          ), // RefreshIndicator
        ),
      ],
    );
  }

  Widget _card(Map<String, dynamic> r) {
    final c = AppColors.of(context);
    return Pressable(
      scale: 0.98,
      onTap: () => widget.onNavigate('detail', requestId: r['id'] as int),
      child: Container(
        margin: const EdgeInsets.only(bottom: 11),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          boxShadow: AppTokens.shadowSm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: c.primarySoft,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(Icons.description_outlined, color: c.primary, size: 20),
                ),
                ApiStatusChip('${r['status']}', label: statusLabelOf(r)),
              ],
            ),
            const SizedBox(height: 10),
            Text('${r['document_type']}',
                style: TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.ink)),
            const SizedBox(height: 3),
            Text('${r['reference_number']}',
                style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
            const SizedBox(height: 11),
            Container(
              padding: EdgeInsets.only(top: 10),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: c.border))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Updated ${_short('${r['updated_at'] ?? ''}')}',
                      style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
                  Icon(Icons.chevron_right, size: 18, color: c.muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pager(_Page data) {
    final c = AppColors.of(context);
    final canBack = data.page > 1;
    final canNext = data.page < data.pages;
    return Container(
      margin: const EdgeInsets.only(top: 3),
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: c.borderSoft),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('Page ${data.page} of ${data.pages} · ${data.total} total',
              style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
          Row(
            children: [
              _pageButton(Icons.chevron_left, 'Previous page',
                  canBack ? () => _goTo(data.page - 1) : null),
              const SizedBox(width: 6),
              _pageButton(Icons.chevron_right, 'Next page',
                  canNext ? () => _goTo(data.page + 1) : null),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pageButton(IconData icon, String tooltip, VoidCallback? onTap) {
    final c = AppColors.of(context);
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      // Tooltip exposes its message to screen readers, but the button trait
      // is what makes TalkBack/VoiceOver announce it as actionable.
      child: Semantics(
        button: enabled,
        label: tooltip,
        child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          // 44×44 pager buttons — 32px squares were too small for thumbs.
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: enabled ? c.primarySoft : c.fieldBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 19,
            color: enabled
                ? c.primary
                : c.muted.withValues(alpha: 0.4),
          ),
        ),
        ),
      ),
    );
  }

  /// Drafts only belong in the unfiltered, first page: they are not part of
  /// the server's pagination, so repeating them on page 2 would double-count
  /// the resident's list. Filtering by a server status must never mix in rows
  /// the server has not seen.
  bool get _showsDrafts => page == 1 && filter == 'All' && search.isEmpty;

  Widget _draftCards() {
    if (!_showsDrafts) return SizedBox.shrink();
    final drafts = widget.sync.drafts;
    if (drafts.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        for (int i = 0; i < drafts.length; i++)
          SoftRise(
            delay: Duration(milliseconds: i * 60),
            child: _draftCard(drafts[i]),
          ),
      ],
    );
  }

  Widget _draftCard(RequestDraft d) {
    final c = AppColors.of(context);
    final failed = d.state == DraftState.failed;
    return Pressable(
      scale: 0.98,
      onTap: () => widget.onNavigate('draft', draftId: d.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 11),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(
              color: (failed ? c.red : c.orange).withValues(alpha: 0.40)),
          boxShadow: AppTokens.shadowSm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: failed ? c.redSoft : c.orangeSoft,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                      failed
                          ? Icons.error_outline
                          : Icons.cloud_upload_outlined,
                      color: failed ? c.red : c.orange,
                      size: 20),
                ),
                ApiStatusChip(d.statusLabel),
              ],
            ),
            const SizedBox(height: 10),
            Text(d.docName,
                style: TextStyle(
                    fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.ink)),
            const SizedBox(height: 3),
            Text(d.localRef,
                style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
            if (failed && (d.error ?? '').isNotEmpty) ...[
              const SizedBox(height: 7),
              Text('${d.error}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppTokens.fsMeta, color: c.red, height: 1.5)),
            ],
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.only(top: 10),
              decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.border))),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                      failed
                          ? 'Saved ${_shortStamp(d.createdAt)} · needs attention'
                          : 'Saved ${_shortStamp(d.createdAt)} · not sent yet',
                      style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
                  Icon(Icons.chevron_right, size: 18, color: c.muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _short(String iso) {
    final d = parseServerStamp(iso);
    if (d == null) return iso.isEmpty ? 'recently' : iso;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  /// Date-only label for a device draft's own (already local) timestamp.
  String _shortStamp(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }
}

/// Filters offered above the list: the full pipeline plus the branch
/// statuses a resident is shown. Keeping these in step with
/// [statusPipeline] matters — a missing chip is a status the resident
/// can't filter to.
const _filters = [
  'All',
  'Submitted',
  'Under Review',
  'Processing',
  'Ready for Pickup',
  'Completed',
  'Needs Correction',
  'Cancelled',
];

class _Page {
  _Page(this.items, this.total, this.pages, this.page);
  final List<Map<String, dynamic>> items;
  final int total;
  final int pages;
  final int page;
}

/// Shown when the server list failed but saved drafts are on screen. A full
/// LoadError would wrongly imply the whole screen is unusable.
class _OfflineNote extends StatelessWidget {
  const _OfflineNote();

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: c.fieldBg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_outlined, size: 18, color: c.muted),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Couldn’t refresh sent requests. Your saved requests above are safe.',
              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Pending (offline) request detail ──────────────────────
class PendingRequestScreen extends StatelessWidget {
  const PendingRequestScreen({
    super.key,
    required this.sync,
    required this.draftId,
    required this.onNavigate,
  });
  final OfflineSync sync;
  final String draftId;
  final ResidentNav onNavigate;

  Future<void> _sendNow(BuildContext context) async {
    await sync.syncNow();
    if (!context.mounted) return;
    final after = sync.draftById(draftId);
    final message = sync.needsSignIn
        ? 'Your session expired. Sign in again to send this request.'
        : after == null
            ? 'Sent! Open My Requests to see the reference number.'
            : 'Still offline. We’ll keep trying in the background.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _delete(BuildContext context) async {
    final c = AppColors.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this saved request?'),
        content: const Text(
            'It was never sent to the barangay office, so deleting it cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep it')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Delete', style: TextStyle(color: c.red))),
        ],
      ),
    );
    if (confirm != true) return;
    await sync.deleteDraft(draftId);
    onNavigate('requests');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final draft = sync.draftById(draftId);
    return Column(
      children: [
        FloatingBackHeader(onBack: () => onNavigate('requests')),
        Expanded(
          child: draft == null
              ? _sentElsewhere(c)
              : SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
                  child: Column(
                    children: [
                      SoftRise(child: _summary(c, draft)),
                      const SizedBox(height: 12),
                      SoftRise(delay: 80.ms, child: _status(c, draft)),
                      const SizedBox(height: 12),
                      SoftRise(delay: 120.ms, child: _explainer(c)),
                      const SizedBox(height: 14),
                      if (draft.state == DraftState.queued)
                        SoftRise(
                          delay: 160.ms,
                          child: FlowButton(
                              label: 'Send now',
                              icon: Icons.send_outlined,
                              full: true,
                              onTap: () => _sendNow(context)),
                        )
                      else
                        SoftRise(
                          delay: 160.ms,
                          child: FlowButton(
                              label: 'Try again',
                              icon: Icons.refresh,
                              full: true,
                              onTap: () async {
                                await sync.retryDraft(draft.id);
                                if (!context.mounted) return;
                                final after = sync.draftById(draft.id);
                                final message = sync.needsSignIn
                                    ? 'Your session expired. Sign in again to send this request.'
                                    : after == null
                                        ? 'Sent! Open My Requests to see the reference number.'
                                        : after.state == DraftState.failed
                                            ? 'Still not accepted. Check the message above.'
                                            : 'Still offline. We’ll keep trying in the background.';
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(content: Text(message)));
                              }),
                        ),
                      const SizedBox(height: 8),
                      SoftRise(
                        delay: 200.ms,
                        child: FlowButton(
                            label: 'Delete saved request',
                            danger: true,
                            full: true,
                            onTap: () => _delete(context)),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _summary(AppColors c, RequestDraft d) {
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: c.borderSoft),
        boxShadow: AppTokens.shadowSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Eyebrow('Draft reference'),
                    const SizedBox(height: 3),
                    Text(d.localRef,
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.36)),
                  ],
                ),
              ),
              ApiStatusChip(d.statusLabel),
            ],
          ),
          Container(
              height: 1,
              color: c.border,
              margin: EdgeInsets.symmetric(vertical: 7)),
          Text('Document', style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
          const SizedBox(height: 5),
          Text(d.docName,
              style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
          SizedBox(height: 5),
          Text('Purpose', style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
          const SizedBox(height: 5),
          Text(d.purpose,
              style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
          if (d.requestType != null && d.requestType!.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text('Request type',
                style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
            const SizedBox(height: 5),
            Text(d.requestType!,
                style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
          ],
          const SizedBox(height: 5),
          Text('Saved on this device',
              style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
          const SizedBox(height: 5),
          Text(formatTimelineStamp(d.createdAt),
              style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _status(AppColors c, RequestDraft d) {
    final failed = d.state == DraftState.failed;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: failed ? c.redSoft : c.orangeSoft,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(failed ? Icons.error_outline : Icons.cloud_off_outlined,
              size: 20, color: failed ? c.red : c.orange),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    failed
                        ? 'The barangay office didn’t accept this request'
                        : 'Waiting for internet',
                    style: TextStyle(
                        fontSize: AppTokens.fsSmall,
                        fontWeight: FontWeight.w700,
                        color: failed ? c.red : c.bannerFg)),
                const SizedBox(height: 3),
                Text(
                    failed
                        ? '${d.error ?? 'It could not be submitted.'} You can try again, or delete it and start over.'
                        : 'Your request is saved on this device. It will be submitted automatically as soon as the barangay server is reachable.',
                    style: TextStyle(
                        fontSize: AppTokens.fsSmall,
                        height: 1.6,
                        color: failed ? c.red : c.bannerSub)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _explainer(AppColors c) {
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: c.primarySoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: c.primaryDark, size: 20),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'This hasn’t reached the barangay office yet, so it isn’t in the staff queue. You’ll get a BF- reference number once it is sent.',
              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sentElsewhere(AppColors c) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(
                  color: c.greenSoft,
                  borderRadius: BorderRadius.circular(16)),
              child: Icon(Icons.task_alt, size: 30, color: c.green),
            ),
            const SizedBox(height: 12),
            const Text('This request is no longer saved here',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: AppTokens.fsBody, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text(
                'It was either sent to the barangay office or deleted. Check My Requests for its current status.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted, height: 1.6)),
            const SizedBox(height: 14),
            FlowButton(
                label: 'Open My Requests',
                secondary: true,
                onTap: () => onNavigate('requests')),
          ],
        ),
      ),
    );
  }
}

// ── Request detail ────────────────────────────────────────
class RequestDetailScreen extends StatefulWidget {
  const RequestDetailScreen({super.key, required this.api, required this.requestId, required this.onNavigate});
  final ApiClient api;
  final int requestId;
  final ResidentNav onNavigate;

  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen>
    with LiveRefresh {
  late Future<_Detail> _future;

  /// What the detail last rendered, tracked by the builder — see
  /// [_RequestListScreenState].
  _Detail? _shown;

  @override
  List<String> get livePrefixes => ['/api/requests/${widget.requestId}'];

  @override
  void onLiveRefresh() => _refreshQuiet();

  /// Same deal as the list: fetch quietly, rebuild only when the server's
  /// answer changed — that is when a staff approval finally lands.
  Future<void> _refreshQuiet() async {
    // A reload during an upload would race the caller against the server.
    if (_uploading) return;
    try {
      final next = await _load();
      if (!mounted) return;
      if (_shown != null && _sameDetail(_shown!, next)) return;
      setState(() {
        _future = Future.value(next);
      });
    } catch (_) {
      // Keep showing what's on screen.
    }
  }

  bool _sameDetail(_Detail a, _Detail b) =>
      jsonEquals(a.detail, b.detail) && jsonEquals(a.history, b.history);

  @override
  void initState() {
    super.initState();
    _future = _load();
    startLiveRefresh();
  }

  @override
  void dispose() {
    stopLiveRefresh();
    super.dispose();
  }

  Future<_Detail> _load() async {
    final id = widget.requestId;
    final detail = await fetch('/api/requests/$id',
        () => widget.api.get('/api/requests/$id'));
    final history = await fetch('/api/requests/$id/history',
        () => widget.api.get('/api/requests/$id/history'));
    return _Detail(
      Map<String, dynamic>.from(detail['data'] as Map),
      List<Map<String, dynamic>>.from(history['data'] as List),
    );
  }

  Future<void> _cancel() async {
    final c = AppColors.of(context);
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel request?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Keep it')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Cancel request', style: TextStyle(color: c.red))),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await widget.api.post('/api/requests/${widget.requestId}/cancel', {});
      if (mounted) {
        // The status changed, so cached detail + any list holding this
        // request is stale.
        invalidateApiCache('/api/requests');
        setState(() {
          _future = _load();
        });
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  Future<void> _resubmit(String purpose) async {
    try {
      await widget.api.post('/api/requests/${widget.requestId}/resubmit', {'purpose': purpose});
      if (mounted) {
        invalidateApiCache('/api/requests');
        setState(() {
          _future = _load();
        });
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  static const _uploadable = {'Submitted', 'Under Review', 'Needs Correction'};
  bool _uploading = false;

  Future<void> _download(Map<String, dynamic> att) async {
    try {
      final bytes = await widget.api
          .downloadBytes('/api/requests/${widget.requestId}/attachments/${att['id']}/download');
      final where = await saveBytes(bytes, '${att['file_name']}');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(where)));
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Download failed on this device.')));
      }
    }
  }

  Future<void> _addFile({DocSlot? slot}) async {
    final extensions = slot?.pickerExtensions ?? const ['jpg', 'jpeg', 'png', 'pdf'];
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (file == null || !mounted) return;
    final len = await file.length() ?? file.lengthSync() ?? 0;
    if (!mounted) return;
    // The slot's own cap wins when it is stricter than the global 5 MB.
    final capMb =
        (slot?.maxMb != null && slot!.maxMb! < 5) ? slot.maxMb! : 5;
    if (len > capMb * 1024 * 1024) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('File exceeds the $capMb MB limit.')));
      return;
    }
    final ext = file.name.toLowerCase().split('.').last;
    if (slot != null && !extensions.contains(ext)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${slot.label} accepts ${slot.acceptLabel} only.')));
      return;
    }
    setState(() => _uploading = true);
    try {
      final fields = <String, String>{
        if (slot != null && slot.key.isNotEmpty) 'requirement_key': slot.key,
      };
      if (file.path != null && !kIsWeb) {
        await widget.api.upload(
          '/api/requests/${widget.requestId}/attachments',
          file.path!,
          'file',
          fields: fields,
        );
      } else {
        final bytes = await file.readAsBytes();
        await widget.api.uploadBytes(
          '/api/requests/${widget.requestId}/attachments',
          bytes,
          file.name,
          'file',
          fields: fields,
        );
      }
      if (mounted) {
        // The attachment list (and the checklist it drives) just changed.
        invalidateApiCache('/api/requests/${widget.requestId}');
        invalidateApiCache('/api/requests');
        setState(() {
          _future = _load();
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('File uploaded.')));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        FloatingBackHeader(onBack: () => widget.onNavigate('requests')),
        Expanded(
          child: FutureBuilder<_Detail>(
            future: _future,
            builder: (context, snap) {
              if (snap.data != null) _shown = snap.data;
              if (snap.connectionState != ConnectionState.done) {
                return const SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(18, 12, 18, 32),
                  child: Column(
                    children: [
                      ShimmerCard(height: 160, radius: 20),
                      SizedBox(height: 12),
                      ShimmerCard(height: 220, radius: 20),
                    ],
                  ),
                );
              }
              if (snap.hasError || !snap.hasData) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: LoadError(
                    message: 'Could not load this request.',
                    onRetry: () => setState(() {
                      _future = _load();
                    }),
                  ),
                );
              }
              return _content(snap.data!);
            },
          ),
        ),
      ],
    );
  }

  Widget _content(_Detail d) {
    final c = AppColors.of(context);
    final req = d.detail;
    final history = d.history;
    final nodes = buildTimelineNodes(req, history,
        labels: StatusLabels.fromRequest(req));
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 30),
      child: Column(
        children: [
          // request-summary
          SoftRise(
            child: Container(
              padding: const EdgeInsets.all(17),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                border: Border.all(color: c.borderSoft),
                boxShadow: AppTokens.shadowSm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Eyebrow('Reference number'),
                            SizedBox(height: 3),
                            Text('${req['reference_number']}',
                                style: TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.36)),
                          ],
                        ),
                      ),
                      ApiStatusChip('${req['status']}', label: statusLabelOf(req)),
                    ],
                  ),
                  Container(height: 1, color: c.border, margin: EdgeInsets.symmetric(vertical: 7)),
                  Text('Document', style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
                  const SizedBox(height: 5),
                  Text('${req['document_type']}',
                      style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                  SizedBox(height: 5),
                  Text('Purpose', style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
                  const SizedBox(height: 5),
                  Text('${req['purpose']}',
                      style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                  if ((req['staff_remarks'] ?? '') != '') ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: c.primarySoft, borderRadius: BorderRadius.circular(12)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Staff remarks',
                              style: TextStyle(
                                  fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.primaryDark)),
                          Text('${req['staff_remarks']}',
                              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.primaryDark)),
                        ],
                      ),
                    ),
                  ],
                  if ((req['pickup_instructions'] ?? '') != '') ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                          color: c.greenSoft, borderRadius: BorderRadius.circular(12)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Pickup instructions',
                              style: TextStyle(
                                  fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.green)),
                          Text('${req['pickup_instructions']}',
                              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.green)),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          // timeline-card: every pipeline stage, past and upcoming —
          // a fresh request shows Submitted current with the rest pending
          // instead of a single lonely node.
          SoftRise(
            delay: 80.ms,
            child: Container(
              padding: const EdgeInsets.fromLTRB(17, 17, 17, 17),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                border: Border.all(color: c.borderSoft),
                boxShadow: AppTokens.shadowSm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeading(title: 'Request timeline', subtitle: 'Track every status change'),
                  const SizedBox(height: 6),
                  if (nodes.isEmpty)
                    Text('No history yet.', style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted))
                  else
                    for (int i = 0; i < nodes.length; i++)
                      TimelineNodeRow(nodes[i], i == nodes.length - 1),
                ],
              ),
            ),
          ),
          // answers-snapshot + attachments
          SoftRise(delay: 100.ms, child: _answersCard(req)),
          SoftRise(delay: 120.ms, child: _attachments(req)),
          const SizedBox(height: 12),
          Container(
            padding: EdgeInsets.all(13),
            decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                Icon(Icons.notifications_active, color: c.primaryDark, size: 20),
                SizedBox(width: 9),
                Expanded(
                  child: Text('We’ll send you an alert here as soon as your request moves forward.',
                      style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted, height: 1.6)),
                ),
              ],
            ),
          ),
          if (req['status'] == 'Needs Correction' &&
              allowsTransition(req, 'Under Review')) ...[
            const SizedBox(height: 12),
            FlowButton(label: 'Resubmit for review', full: true, onTap: () => _resubmit('${req['purpose']}')),
          ],
          // The server decides whether cancellation exists in this barangay;
          // hiding the button here is UX, the API refuses it anyway.
          if (allowsTransition(req, 'Cancelled')) ...[
            const SizedBox(height: 8),
            FlowButton(label: 'Cancel request', danger: true, full: true, onTap: _cancel),
          ],
        ],
      ),
    );
  }

  /// Attachments, grouped by the slots the request was submitted against.
  ///
  /// Phase B: the checklist comes from the request's own **terms snapshot**, so
  /// a later publish never changes what this request still needs. Files with
  /// no slot (Phase A uploads, staff extras) stay visible in a plain list.
  Widget _attachments(Map<String, dynamic> req) {
    final c = AppColors.of(context);
    final atts = List<Map<String, dynamic>>.from((req['attachments'] as List?) ?? []);
    final requirements = List<Map<String, dynamic>>.from(
        (req['requirements'] as List?) ?? []);
    final canAdd = _uploadable.contains(req['status']);

    Map<String, dynamic>? fileFor(String key) {
      for (final a in atts) {
        if ('${a['requirement_key'] ?? ''}' == key) return a;
      }
      return null;
    }

    final slotted = <int>{};
    for (final r in requirements) {
      final f = fileFor('${r['key']}');
      if (f != null) slotted.add(f['id'] as int);
    }
    final extras = [
      for (final a in atts)
        if (!slotted.contains(a['id'])) a,
    ];
    final showAddAny = canAdd && (requirements.isEmpty || extras.isEmpty);

    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: c.borderSoft),
        boxShadow: AppTokens.shadowSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                  requirements.isEmpty
                      ? 'Attachments (${atts.length})'
                      : 'Requirements (${requirements.where((r) => r['fulfilled'] == true).length}/${requirements.length})',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              if (showAddAny)
                _uploading
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : GestureDetector(
                        onTap: () => _addFile(),
                        // Full-height hit area: this inline link is only
                        // ~18px of ink, but fingers need 44px.
                        behavior: HitTestBehavior.opaque,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 13),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.upload_file,
                                  size: 18, color: c.primary),
                              SizedBox(width: 4),
                              Text('Add file',
                                  style: TextStyle(
                                      fontSize: AppTokens.fsSmall,
                                      fontWeight: FontWeight.w700,
                                      color: c.primary)),
                            ],
                          ),
                        ),
                      ),
            ],
          ),
          if (requirements.isEmpty && atts.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('No files attached yet.', style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
            ),
          for (final r in requirements)
            _requirementRow(
              c,
              r,
              fileFor('${r['key']}'),
              canAdd: canAdd,
            ),
          if (extras.isNotEmpty) ...[
            if (requirements.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 2),
                child: Text('Other files',
                    style: TextStyle(
                        fontSize: AppTokens.fsMeta,
                        fontWeight: FontWeight.w700,
                        color: c.muted)),
              ),
            for (final a in extras) _fileRow(c, a),
          ],
        ],
      ),
    );
  }

  Widget _requirementRow(AppColors c, Map<String, dynamic> r,
      Map<String, dynamic>? file,
      {required bool canAdd}) {
    final key = '${r['key'] ?? ''}';
    final label = '${r['label'] ?? key}';
    final required = r['required'] == true;
    final fulfilled = r['fulfilled'] == true || file != null;
    final slot = DocSlot.tryParse({
      'key': key,
      'label': label,
      'required': required,
    });
    return Padding(
      padding: const EdgeInsets.only(top: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: fulfilled ? c.greenSoft : c.primarySoft,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
                fulfilled ? Icons.check : Icons.upload_file_outlined,
                size: 17,
                color: fulfilled ? c.green : c.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                Text(
                    fulfilled
                        ? (file == null ? 'Attached' : '${file['file_name']}')
                        : (required ? 'Required — not attached yet' : 'Optional'),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: AppTokens.fsMeta,
                        color: fulfilled ? c.muted : (required ? c.orange : c.muted))),
              ],
            ),
          ),
          if (_uploading && canAdd)
            const Padding(
              padding: EdgeInsets.all(8),
              child: SizedBox(
                  width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else ...[
            if (canAdd)
              TextButton(
                onPressed: () => _addFile(slot: slot),
                child: Text(fulfilled ? 'Replace' : 'Attach',
                    style: const TextStyle(fontSize: AppTokens.fsMeta)),
              ),
            if (file != null)
              IconButton(
                tooltip: 'Download',
                onPressed: () => _download(file),
                icon: Icon(Icons.download_outlined, color: c.primary, size: 20),
              ),
          ],
        ],
      ),
    );
  }

  Widget _fileRow(AppColors c, Map<String, dynamic> a) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: '${a['file_name']}'.toLowerCase().endsWith('.pdf')
                  ? c.redSoft
                  : c.primarySoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
                '${a['file_name']}'.toLowerCase().endsWith('.pdf')
                    ? Icons.picture_as_pdf_outlined
                    : Icons.image_outlined,
                color: '${a['file_name']}'.toLowerCase().endsWith('.pdf')
                    ? c.red
                    : c.primary,
                size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${a['file_name']}',
                    style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                Text(
                    '${(((a['size_bytes'] ?? 0) as int) / 1024).toStringAsFixed(0)} KB',
                    style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Download',
            onPressed: () => _download(a),
            icon: Icon(Icons.download_outlined, color: c.primary),
          ),
        ],
      ),
    );
  }

  /// The answers this request was submitted with, labelled by the snapshot's
  /// own field labels — never the live catalog, which may have moved on.
  Widget _answersCard(Map<String, dynamic> req) {
    final c = AppColors.of(context);
    final form = Map<String, dynamic>.from((req['form_data'] as Map?) ?? {});
    final terms = Map<String, dynamic>.from((req['terms'] as Map?) ?? {});
    final snapshot = DocumentSchema.fromJson(terms['schema']);
    if (form.isEmpty) return const SizedBox.shrink();

    final rows = <MapEntry<String, String>>[];
    final seen = <String>{};
    for (final f in snapshot.fields) {
      if (!form.containsKey(f.key)) continue;
      seen.add(f.key);
      final value = form[f.key];
      rows.add(MapEntry(f.label, f.isCheckbox ? (value == true ? 'Yes' : 'No') : '$value'));
    }
    // Keep an answer whose field was since removed from the schema visible.
    for (final entry in form.entries) {
      if (seen.contains(entry.key)) continue;
      final value = entry.value;
      rows.add(MapEntry(
          entry.key.replaceAll('_', ' '),
          value is bool ? (value ? 'Yes' : 'No') : '$value'));
    }

    return Container(
      padding: const EdgeInsets.all(17),
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: c.borderSoft),
        boxShadow: AppTokens.shadowSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text('Your answers',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              if (terms['version_number'] != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                      color: c.primarySoft, borderRadius: BorderRadius.circular(6)),
                  child: Text('v${terms['version_number']}',
                      style: TextStyle(
                          fontSize: AppTokens.fsEyebrow,
                          fontWeight: FontWeight.w700,
                          color: c.primaryDark)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(row.key,
                        style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: Text(row.value,
                        style: const TextStyle(
                            fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Detail {
  _Detail(this.detail, this.history);
  final Map<String, dynamic> detail;
  final List<Map<String, dynamic>> history;
}

// ── Notifications ─────────────────────────────────────────
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen(
      {super.key, required this.api, required this.onNavigate, this.onBack});
  final ApiClient api;
  final ResidentNav onNavigate;

  /// Where the header back button returns. The shell supplies the view the
  /// bell was tapped from so leaving the inbox doesn't always dump the
  /// resident on Home.
  final VoidCallback? onBack;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen>
    with LiveRefresh {
  late Future<_Notifs> _future;

  /// What the inbox last rendered, tracked by the builder — see
  /// [_RequestListScreenState].
  _Notifs? _shown;

  @override
  List<String> get livePrefixes => const ['/api/notifications'];

  /// The inbox is the screen a resident waits on, so it polls faster than
  /// the rest of the app.
  @override
  Duration get liveInterval => const Duration(seconds: 5);

  @override
  void onLiveRefresh() => _refreshQuiet();

  /// Quiet reload: the poll must not blank the inbox into skeletons every
  /// few seconds, but a staff approval must appear without reopening.
  Future<void> _refreshQuiet() async {
    try {
      final next = await _load();
      if (!mounted) return;
      if (_shown != null && _sameNotifs(_shown!, next)) return;
      setState(() {
        _future = Future.value(next);
      });
    } catch (_) {
      // Keep the current inbox.
    }
  }

  bool _sameNotifs(_Notifs a, _Notifs b) =>
      a.unread == b.unread && jsonEquals(a.items, b.items);

  @override
  void initState() {
    super.initState();
    _future = _load();
    startLiveRefresh();
  }

  @override
  void dispose() {
    stopLiveRefresh();
    super.dispose();
  }

  Future<_Notifs> _load() async {
    final res =
        await fetch('/api/notifications', () => widget.api.get('/api/notifications'));
    final data = Map<String, dynamic>.from(res['data'] as Map);
    return _Notifs(
      List<Map<String, dynamic>>.from(data['items'] as List),
      data['unread_count'] as int,
    );
  }

  Future<void> _open(Map<String, dynamic> n) async {
    if (n['is_read'] != true) {
      try {
        await widget.api.patch('/api/notifications/${n['id']}/read', {});
        invalidateApiCache('/api/notifications');
      } catch (_) {}
      if (mounted) {
        setState(() {
          _future = _load();
        });
      }
    }
    final rid = n['request_id'];
    if (rid != null && mounted) widget.onNavigate('detail', requestId: rid as int);
  }

  /// Guards the double-tap: each press is a POST, and the row only flips after
  /// the server answers.
  bool _markingAll = false;

  Future<void> _markAll() async {
    if (_markingAll) return;
    setState(() => _markingAll = true);
    try {
      await widget.api.post('/api/notifications/read-all', {});
      invalidateApiCache('/api/notifications');
      // Quiet: the rows flip to read without the whole inbox blinking back
      // into skeletons.
      await _refreshQuiet();
    } on ApiException catch (e) {
      _markAllFailed(e.message);
    } catch (_) {
      // No try/catch at all before this: an offline tap threw an unhandled
      // async error and the button looked inert.
      _markAllFailed(null);
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  void _markAllFailed(String? message) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(message ?? 'Could not reach the server. Nothing was marked read.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        FloatingBackHeader(
            onBack: widget.onBack ?? () => widget.onNavigate('home')),
        Expanded(
          child: FutureBuilder<_Notifs>(
            future: _future,
            builder: (context, snap) {
              if (snap.data != null) _shown = snap.data;
              if (snap.connectionState != ConnectionState.done) {
                return const SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(18, 12, 18, 32),
                  child: Column(
                    children: [
                      ShimmerCard(height: 76, radius: 20),
                      SizedBox(height: 9),
                      ShimmerCard(height: 76, radius: 20),
                    ],
                  ),
                );
              }
              if (snap.hasError) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: LoadError(
                    message: 'Could not load notifications.',
                    onRetry: () => setState(() {
                      _future = _load();
                    }),
                  ),
                );
              }
              final items = snap.data!.items;
              final unread = snap.data!.unread;
              if (items.isEmpty) {
                return const EmptyState(
                    icon: Icons.notifications_outlined,
                    text: EmptyCopy.nothingYet);
              }
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Eyebrow(unread > 0 ? '$unread unread' : 'All caught up'),
                        if (unread > 0)
                          FigmaTextButton(
                            label: 'Mark all as read',
                            onTap: _markingAll ? null : _markAll,
                          )
                        else
                          const SizedBox.shrink(),
                      ],
                    ),
                    const SizedBox(height: 10),
                    for (int i = 0; i < items.length; i++)
                      SoftRise(delay: Duration(milliseconds: i * 60), child: _row(items[i])),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _row(Map<String, dynamic> n) {
    final c = AppColors.of(context);
    final unread = n['is_read'] != true;
    final completed = ('${n['title']}'.toLowerCase().contains('complet') ||
        '${n['body']}'.toLowerCase().contains('complet'));
    final when = formatTimelineDateTime('${n['created_at'] ?? ''}');
    return Pressable(
      scale: 0.98,
      onTap: () => _open(n),
      child: Container(
        margin: const EdgeInsets.only(bottom: 9),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          boxShadow: AppTokens.shadowSm,
        ),
        child: Stack(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: completed ? c.greenSoft : c.primarySoft,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(completed ? Icons.task_alt : Icons.manage_search,
                      color: completed ? c.green : c.primary, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${n['title']}',
                          style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                      Padding(
                        padding: const EdgeInsets.only(top: 3, bottom: 3, right: 10),
                        child: Text('${n['body']}',
                            style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted, height: 1.5)),
                      ),
                      if (when.isNotEmpty)
                        Text(when,
                            style: TextStyle(fontSize: AppTokens.fsEyebrow, color: c.muted)),
                    ],
                  ),
                ),
              ],
            ),
            if (unread)
              Positioned(
                right: 0,
                top: 2,
                child: Container(
                    width: 7, height: 7, decoration: BoxDecoration(color: c.accent, shape: BoxShape.circle)),
              ),
          ],
        ),
      ),
    );
  }
}

class _Notifs {
  _Notifs(this.items, this.unread);
  final List<Map<String, dynamic>> items;
  final int unread;
}

// ── Profile ───────────────────────────────────────────────
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.session, required this.onNavigate});
  final AuthSession session;
  final ResidentNav onNavigate;

  String get _name => session.profile?['full_name'] as String? ?? 'Resident';
  String get _email => session.user?['email'] as String? ?? '';

  /// Edit the resident's own profile via PUT /api/auth/me. Email/role are
  /// not editable here (the API rejects them), so neither is offered.
  Future<void> _editProfile(BuildContext context) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _EditProfileDialog(session: session),
    );
    if (saved == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Profile updated.')));
    }
  }

  String _initials() {
    final parts = _name.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'R';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      children: [
        MobileHeader(title: 'Profile', barangay: session.barangayName),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
            child: Column(
              children: [
                // profile-hero
                SoftRise(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(0, 7, 0, 22),
                    child: Column(
                      children: [
                        Container(
                          width: 66,
                          height: 66,
                          decoration: BoxDecoration(
                            color: c.primarySoft,
                            borderRadius: BorderRadius.circular(22),
                            boxShadow: AppTokens.shadowSm,
                          ),
                          alignment: Alignment.center,
                          child: Text(_initials(),
                              style: TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w800, color: c.primaryDark)),
                        ),
                        const SizedBox(height: 9),
                        Text(_name,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: -0.36)),
                        Padding(
                          padding: const EdgeInsets.only(top: 2, bottom: 13),
                          child: Text(_email,
                              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
                        ),
                        FlowButton(label: 'Edit profile', secondary: true, icon: Icons.edit, onTap: () => _editProfile(context)),
                      ],
                    ),
                  ),
                ),
                // profile-list
                SoftRise(
                  delay: 80.ms,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 15),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      boxShadow: AppTokens.shadowSm,
                    ),
                    child: Column(
                      children: [
                        _infoRow(
                          c,
                          Icons.account_balance_outlined,
                          'Barangay',
                          session.barangayName ?? '-',
                        ),
                        Container(height: 1, color: c.border),
                        _infoRow(c, Icons.home_outlined, 'Address', '${session.profile?['address'] ?? '-'}'),
                        Container(height: 1, color: c.border),
                        _infoRow(c, Icons.phone_outlined, 'Contact number',
                            '${session.profile?['contact_number'] ?? '-'}'),
                        if ((session.profile?['purok'] as String?)?.isNotEmpty ?? false) ...[
                          Container(height: 1, color: c.border),
                          _infoRow(c, Icons.location_on_outlined, 'Purok',
                              '${session.profile?['purok']}'),
                        ],
                      ],
                    ),
                  ),
                ),
                // settings-list
                SoftRise(
                  delay: 140.ms,
                  child: Container(
                    margin: const EdgeInsets.only(top: 14),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      boxShadow: AppTokens.shadowSm,
                    ),
                    child: Column(
                      children: [
                        _settingRow(c, Icons.badge_outlined, 'Identity check',
                            onTap: () => onNavigate('verification')),
                        Container(height: 1, color: c.border),
                        _settingRow(c, Icons.settings_outlined, 'Settings',
                            onTap: () => onNavigate('settings')),
                        Container(height: 1, color: c.border),
                        _settingRow(c, Icons.logout, 'Log out', danger: true,
                            onTap: () => session.signOut()),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _infoRow(AppColors c, IconData icon, String small, String strong) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Row(
          children: [
            Icon(icon, color: c.primary, size: 22),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(small, style: TextStyle(fontSize: AppTokens.fsEyebrow, color: c.muted)),
                  const SizedBox(height: 2),
                  Text(strong, style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _settingRow(AppColors c, IconData icon, String label, {bool danger = false, VoidCallback? onTap}) {
    final color = danger ? c.red : c.iconBtnFg;
    return Pressable(
      onTap: onTap,
      child: SizedBox(
        // Stretch to the card's full width so the empty space between the
        // label and the chevron is part of the row's tap target.
        width: double.infinity,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
          child: Row(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(width: 11),
              Expanded(
                child: Text(label, style: TextStyle(fontSize: AppTokens.fsSmall, color: color, fontWeight: FontWeight.w500)),
              ),
              Icon(Icons.chevron_right, color: danger ? c.red : c.muted, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// The profile edit form, as its own widget so the five controllers have an
/// owner that disposes them (they used to be built inside the calling method
/// and never released).
///
/// `scrollable: true` is load-bearing, not decoration: five fields plus the
/// keyboard inset do not fit a phone dialog, and without it the content Column
/// overflowed by 36px at 390x844 with the keyboard up, clipping the last field
/// and pushing the actions row out of reach.
class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog({required this.session});
  final AuthSession session;

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  late final _name = TextEditingController(
      text: '${widget.session.profile?['full_name'] ?? ''}');
  late final _address = TextEditingController(
      text: '${widget.session.profile?['address'] ?? ''}');
  late final _contact = TextEditingController(
      text: '${widget.session.profile?['contact_number'] ?? ''}');
  late final _purok =
      TextEditingController(text: '${widget.session.profile?['purok'] ?? ''}');
  late final _birthdate = TextEditingController(
      text: '${widget.session.profile?['birthdate'] ?? ''}');

  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _contact.dispose();
    _purok.dispose();
    _birthdate.dispose();
    super.dispose();
  }

  /// Clears the banner as soon as the resident starts fixing things, so a stale
  /// "required" message never sits there after the field was filled.
  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_name.text.trim().isEmpty) {
      setState(() => _error = 'Full name is required.');
      return;
    }
    if (_address.text.trim().isEmpty) {
      setState(() => _error = 'Address is required.');
      return;
    }
    // Same rule as registration: an unusable number is caught here, in the
    // dialog's own banner, instead of being saved verbatim.
    final contactNumber = ContactNumber.normalize(_contact.text);
    if (contactNumber == null) {
      setState(() => _error = ContactNumber.error);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.session.updateProfile({
        'full_name': _name.text.trim(),
        'address': _address.text.trim(),
        'contact_number': contactNumber,
        // Phase D: both optional; the server range-checks the date.
        'purok': _purok.text.trim(),
        'birthdate': _birthdate.text.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = e.message;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not reach the server.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return AlertDialog(
      scrollable: true,
      title: const Text('Edit profile'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              onChanged: (_) => _clearError(),
              decoration: const InputDecoration(labelText: 'Full name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _address,
              onChanged: (_) => _clearError(),
              decoration: const InputDecoration(labelText: 'Address'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _contact,
              keyboardType: TextInputType.phone,
              onChanged: (_) => _clearError(),
              decoration: const InputDecoration(
                labelText: 'Contact number (optional)',
                hintText: ContactNumber.example,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _purok,
              decoration: const InputDecoration(
                  labelText: 'Purok / sitio (optional)'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _birthdate,
              decoration: const InputDecoration(
                  labelText: 'Birthdate (YYYY-MM-DD, optional)'),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(_error!,
                    style: TextStyle(
                        fontSize: AppTokens.fsSmall, color: c.red)),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        if (_saving)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: SizedBox(
                width: 20, height: 20,
                child: CircularProgressIndicator(strokeWidth: 2)),
          )
        else
          FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
