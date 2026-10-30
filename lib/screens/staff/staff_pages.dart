// Staff Overview + Request queue + Review — live API, exact Figma v2.
import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/fetch_cache.dart';
import '../../api/file_download.dart';
import '../../api/workflow.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/figma_motion.dart';
import '../../widgets/pull_refresh.dart';
import '../../widgets/status_timeline.dart';
import 'staff_app.dart';
import 'staff_chrome.dart';

// Review actions live in the review header (staff_app.dart) — see
// _headerNextSteps there. The body keeps history, attachments, and
// resident info only.

// ── Overview ──────────────────────────────────────────────
class StaffOverview extends StatefulWidget {
  const StaffOverview({super.key, required this.api, required this.onNavigate});
  final ApiClient api;
  final StaffNav onNavigate;

  @override
  State<StaffOverview> createState() => _StaffOverviewState();
}

class _StaffOverviewState extends State<StaffOverview> {
  late Future<_Overview> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<int> _count(String? status) async {
    final query = <String, String>{'per_page': '1'};
    if (status != null) query['status'] = status;
    final key = '/api/requests?per_page=1${status == null ? '' : '&status=$status'}';
    final res = await fetch(key, () => widget.api.get('/api/requests', query: query));
    return (res['data'] as Map)['total'] as int;
  }

  Future<_Overview> _load() async {
    final counts = await Future.wait([
      _count('Submitted'),
      _count('Under Review'),
      _count('Processing'),
      _count('Ready for Pickup'),
      _count(null),
    ]);
    final recentRes = await fetch(
      '/api/requests?per_page=5',
      () => widget.api.get('/api/requests', query: {'per_page': '5'}),
    ) as Map<String, dynamic>;
    final recent = List<Map<String, dynamic>>.from((recentRes['data'] as Map)['items'] as List);
    final sampleRes = await fetch(
      '/api/requests?per_page=100',
      () => widget.api.get('/api/requests', query: {'per_page': '100'}),
    ) as Map<String, dynamic>;
    final sample = List<Map<String, dynamic>>.from((sampleRes['data'] as Map)['items'] as List);
    final byType = <String, int>{};
    for (final r in sample) {
      final t = '${r['document_type'] ?? 'Other'}';
      byType[t] = (byType[t] ?? 0) + 1;
    }
    final top = byType.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    // The bars are shares of the sampled page, not of every request ever — the
    // denominator must match the sample or the percentages lie.
    return _Overview(
        counts, recent, top.take(3).toList(), counts[4], sample.length);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Overview>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
                staffGutter(context), 26, staffGutter(context), 42),
            child: const Column(
              children: [
                ShimmerCard(height: 120, radius: 28),
                SizedBox(height: 17),
                ShimmerCard(height: 300, radius: 28),
              ],
            ),
          );
        }
        if (snap.hasError || !snap.hasData) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(38),
            child: LoadError(
              message: 'Could not load the overview. Check the API connection.',
              onRetry: () => setState(() {
                _future = _load();
              }),
            ),
          );
        }
        return _content(context, snap.data!);
      },
    );
  }

  Widget _content(BuildContext context, _Overview data) {
    final c = AppColors.of(context);
    final metrics = [
      (Icons.inbox_outlined, 'New submitted', '${data.counts[0]}', 'in queue',
          c.primarySoft, c.primary),
      (Icons.manage_search_outlined, 'Under review', '${data.counts[1]}', 'active now',
          c.orangeSoft, c.orange),
      (Icons.pending_actions_outlined, 'Processing', '${data.counts[2]}', 'on schedule',
          c.purpleSoft, c.purple),
      (Icons.inventory_2_outlined, 'Ready for pickup', '${data.counts[3]}', 'awaiting pickup',
          c.greenSoft, c.green),
    ];
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          staffGutter(context), 26, staffGutter(context), 42),
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final cols = box.maxWidth > 1050 ? 4 : (box.maxWidth > 600 ? 2 : 2);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 17,
                  mainAxisSpacing: 17,
                  mainAxisExtent: 150,
                ),
                itemCount: 4,
                itemBuilder: (_, i) {
                  final m = metrics[i];
                  return SoftRise(
                    delay: Duration(milliseconds: i * 70),
                    child: _MetricCard(
                      icon: m.$1,
                      label: m.$2,
                      value: m.$3,
                      note: m.$4,
                      iconBg: m.$5,
                      iconFg: m.$6,
                    ),
                  );
                },
              );
            },
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, box) {
              final c = AppColors.of(context);
              final wide = box.maxWidth > 900;
              final table = Panel(
                title: 'Outstanding requests',
                subtitle: 'Requests that need your team’s attention',
                action: FlowButton(
                    label: 'View all',
                    icon: Icons.arrow_forward,
                    secondary: true,
                    onTap: () => widget.onNavigate('requests')),
                child: data.recent.isEmpty
                    ? const EmptyState(
                        icon: Icons.inbox_outlined, text: EmptyCopy.nothingYet)
                    : StaffTable(
                        rows: data.recent,
                        onOpen: (id) => widget.onNavigate('review', requestId: id),
                      ),
              );
              final sampleTotal = data.sampleTotal == 0 ? 1 : data.sampleTotal;
              final types = Panel(
                title: 'Requests by type',
                subtitle: 'Share of recent requests',
                child: Column(
                  children: [
                    for (int i = 0; i < data.topTypes.length; i++)
                      Container(
                        padding: const EdgeInsets.fromLTRB(20, 15, 20, 5),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(data.topTypes[i].key, style: const TextStyle(fontSize: AppTokens.fsMeta)),
                                Text('${data.topTypes[i].value}',
                                    style: const TextStyle(fontSize: AppTokens.fsMeta, fontWeight: FontWeight.w700)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            FigmaProgress(
                              value: data.topTypes[i].value / sampleTotal,
                              color: i == 1 ? c.accent : c.primary,
                            ),
                          ],
                        ),
                      ),
                    Container(
                      margin: const EdgeInsets.fromLTRB(20, 19, 20, 16),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: c.primarySoft,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.trending_up, size: 16, color: c.primaryDark),
                              SizedBox(width: 5),
                              Text('Total requests',
                                  style: TextStyle(fontSize: AppTokens.fsMeta, color: c.primaryDark)),
                            ],
                          ),
                          Text('${data.allTotal} requests',
                              style: TextStyle(
                                  fontSize: AppTokens.fsMeta,
                                  fontWeight: FontWeight.w700,
                                  color: c.primaryDark)),
                        ],
                      ),
                    ),
                  ],
                ),
              );
              if (!wide) return table;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 22, child: table),
                  const SizedBox(width: 17),
                  Expanded(flex: 8, child: types),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MetricCard extends StatefulWidget {
  const _MetricCard(
      {required this.icon, required this.label, required this.value, required this.note, required this.iconBg, required this.iconFg});
  final IconData icon;
  final String label;
  final String value;
  final String note;
  final Color iconBg;
  final Color iconFg;
  @override
  State<_MetricCard> createState() => _MetricCardState();
}

class _MetricCardState extends State<_MetricCard> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: AppTokens.ease,
        // No hover lift: shifting the card under the cursor flickers.
        // Hover feedback is the shadow/color change below.
        padding: const EdgeInsets.all(19),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          boxShadow: _hover ? AppTokens.shadowHover : AppTokens.shadowSm,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: widget.iconBg,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(widget.icon, color: widget.iconFg, size: 22),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: c.greenSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(widget.note,
                      style: TextStyle(
                          fontSize: AppTokens.fsEyebrow, color: c.green, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const Spacer(),
            Text(widget.value,
                style: TextStyle(
                    fontSize: 29, fontWeight: FontWeight.w800, letterSpacing: -1.16, height: 1.1)),
            Text(widget.label, style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
          ],
        ),
      ),
    );
  }
}

class _Overview {
  _Overview(this.counts, this.recent, this.topTypes, this.allTotal,
      this.sampleTotal);
  final List<int> counts;
  final List<Map<String, dynamic>> recent;
  final List<MapEntry<String, int>> topTypes;

  /// Every request in the system, regardless of date (status=null total).
  final int allTotal;

  /// Size of the page the type bars were sampled from.
  final int sampleTotal;
}

// ── Requests queue ────────────────────────────────────────
// Canonical keys, never display strings (Phase C): a chip prints the
// barangay's label but always filters by the key the API stores.
const _queueFilters = [
  'All',
  'Submitted',
  'Under Review',
  'Processing',
  'Ready for Pickup',
  'Completed',
  'Cancelled',
  'Needs Correction',
  'Rejected',
];

class StaffRequestsPage extends StatefulWidget {
  const StaffRequestsPage({super.key, required this.api, required this.onNavigate});
  final ApiClient api;
  final StaffNav onNavigate;

  @override
  State<StaffRequestsPage> createState() => _StaffRequestsPageState();
}

class _StaffRequestsPageState extends State<StaffRequestsPage> {
  String filter = 'All';
  String search = '';
  int? docTypeId;
  String docTypeName = 'All document types';
  int page = 1;

  /// Labels learned from the rows the queue has loaded; a status that has not
  /// appeared yet falls back to its canonical name.
  StatusLabels labels = StatusLabels();
  final searchCtl = TextEditingController();
  late Future<_QueuePage> _future;
  late Future<Map<String, int>> _countsFuture;
  late Future<List<Map<String, dynamic>>> _docTypesFuture;

  /// Backend status value for a chip ('All' -> no filter). The chip value is
  /// already the canonical key, so this only strips the "All" sentinel.
  static String? statusParam(String t) {
    if (t == 'All') return null;
    return t;
  }

  @override
  void initState() {
    super.initState();
    _future = _load();
    _countsFuture = _counts();
    _docTypesFuture = _docTypes();
  }

  @override
  void dispose() {
    searchCtl.dispose();
    super.dispose();
  }

  /// Cache key covers every input that changes the result.
  String _cacheKey() {
    final params = <String>['per_page=10', 'page=$page'];
    final status = statusParam(filter);
    if (status != null) params.add('status=$status');
    if (docTypeId != null) params.add('document_type_id=$docTypeId');
    if (search.isNotEmpty) params.add('search=$search');
    return '/api/requests?${params.join('&')}';
  }

  Future<_QueuePage> _load() async {
    final query = <String, String>{'per_page': '10', 'page': '$page'};
    final status = statusParam(filter);
    if (status != null) query['status'] = status;
    if (docTypeId != null) query['document_type_id'] = '$docTypeId';
    if (search.isNotEmpty) query['search'] = search;
    final res = await fetch(_cacheKey(), () => widget.api.get('/api/requests', query: query));
    final data = Map<String, dynamic>.from(res['data'] as Map);
    final items = List<Map<String, dynamic>>.from(data['items'] as List);
    // Every row carries its own label; keep the newest set for the chips.
    labels = labels.mergedWith(StatusLabels.fromItems(items));
    return _QueuePage(
      items,
      data['total'] as int,
      data['pages'] as int,
      data['page'] as int,
    );
  }

  /// Live per-chip totals (cheap per_page=1 count queries, same as Overview).
  Future<Map<String, int>> _counts() async {
    Future<int> countFor(String t) async {
      final q = <String, String>{'per_page': '1', 'page': '1'};
      final status = statusParam(t);
      if (status != null) q['status'] = status;
      final key = '/api/requests?per_page=1&page=1${status == null ? '' : '&status=$status'}';
      final res = await fetch(key, () => widget.api.get('/api/requests', query: q));
      return ((res['data'] as Map)['total'] as int);
    }
    final values = await Future.wait([for (final t in _queueFilters) countFor(t)]);
    return {for (int i = 0; i < _queueFilters.length; i++) _queueFilters[i]: values[i]};
  }

  Future<List<Map<String, dynamic>>> _docTypes() async {
    final res =
        await fetch('/api/document-types', () => widget.api.get('/api/document-types'));
    return List<Map<String, dynamic>>.from(res['data'] as List);
  }

  void _reload() => setState(() {
        _future = _load();
        _countsFuture = _counts();
      });

  void _resetPage() => page = 1;

  bool get hasActiveFilters =>
      filter != 'All' || search.isNotEmpty || docTypeId != null;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return BrandRefreshIndicator(
      // Pull-to-refresh fires the LOUD reload — skeleton + fresh counts —
      // never the quiet live-poll. Awaiting the new futures keeps the
      // spinner up until the data actually lands.
      onRefresh: () async {
        // Explicit pull = ask the server again; _reload alone would be
        // answered from the page cache (queue + status counts all key off
        // /api/requests) and the indicator would flash for one frame.
        invalidateApiCache('/api/requests');
        _reload();
        await _future;
        await _countsFuture;
      },
      child: SingleChildScrollView(
        // Always scrollable so a short queue still overscrolls and can
        // trigger the pull gesture.
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
            staffGutter(context), 26, staffGutter(context), 42),
      child: Column(
        children: [
          // page-toolbar: status chips carry live per-status totals.
          FutureBuilder<Map<String, int>>(
            future: _countsFuture,
            builder: (context, countsSnap) {
              final counts = countsSnap.data;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: c.filterBg,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final t in _queueFilters)
                              GestureDetector(
                                onTap: () {
                                  setState(() {
                                    filter = t;
                                    _resetPage();
                                  });
                                  _reload();
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 250),
                                  curve: AppTokens.ease,
                                  // Chips are tap targets — 44px min height,
                                  // content vertically centered.
                                  constraints:
                                      const BoxConstraints(minHeight: 44),
                                  alignment: Alignment.center,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 13, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: filter == t ? c.surface : Colors.transparent,
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: filter == t ? AppTokens.shadowSm : null,
                                  ),
                                  child: Row(
                                    children: [
                                      Text(
                                          t == 'All' ? 'All' : labels.label(t),
                                          style: TextStyle(
                                              fontSize: AppTokens.fsSmall,
                                              fontWeight:
                                                  filter == t ? FontWeight.w700 : FontWeight.w400,
                                              color: filter == t ? c.primary : c.muted)),
                                      Container(
                                        margin: const EdgeInsets.only(left: 5),
                                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: c.primarySoft,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                            counts == null ? '…' : '${counts[t] ?? 0}',
                                            style: TextStyle(fontSize: AppTokens.fsEyebrow, color: c.primary)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 17),
          FutureBuilder<_QueuePage>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Panel(
                  title: 'Requests',
                  child: DelayedLoading(
                    child: Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ),
                );
              }
              if (snap.hasError || !snap.hasData) {
                return Panel(
                  title: 'Requests',
                  child: LoadError(message: 'Could not load the queue.', onRetry: _reload),
                );
              }
              final data = snap.data!;
              final from = data.total == 0 || data.items.isEmpty
                  ? 0
                  : (data.page - 1) * 10 + 1;
              final to = (data.page - 1) * 10 + data.items.length;
              // Only pages that actually exist — no tappable dead pages.
              final pageNums = <int>[
                for (final n in [data.page - 1, data.page, data.page + 1])
                  if (n >= 1 && n <= data.pages) n,
              ];
              return Panel(
                title: 'Requests',
                subtitle: null,
                child: Column(
                  children: [
                    // table-toolbar
                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 15, 18, 15),
                      child: Row(
                        children: [
                          Expanded(
                            child: FigmaSearchField(
                              controller: searchCtl,
                              hint: 'Search by reference or resident',
                              onSubmitted: (v) {
                                setState(() {
                                  search = v.trim();
                                  _resetPage();
                                });
                                _reload();
                              },
                              // Emptying the box drops the applied query — the
                              // field only applies on submit, so a backspaced
                              // box would otherwise keep the old results.
                              onChanged: (v) {
                                if (v.isNotEmpty || search.isEmpty) return;
                                setState(() {
                                  search = '';
                                  _resetPage();
                                });
                                _reload();
                              },
                            ),
                          ),
                          if (search.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  search = '';
                                  searchCtl.clear();
                                  _resetPage();
                                });
                                _reload();
                              },
                              // The chip stays the size the toolbar wants; the
                              // finger gets a 44px square around it. It used to
                              // be a 38×38 target — under the touch floor, and
                              // only 2px from the search box next to it.
                              behavior: HitTestBehavior.opaque,
                              // Icon-only — needs a name for screen readers.
                              child: Semantics(
                                button: true,
                                label: 'Clear search',
                                child: SizedBox(
                                  width: AppTokens.minTapTarget,
                                  height: AppTokens.minTapTarget,
                                  child: Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: c.redSoft,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Icon(Icons.close,
                                          size: 18, color: c.red),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 12),
                          FutureBuilder<List<Map<String, dynamic>>>(
                            future: _docTypesFuture,
                            builder: (context, typeSnap) {
                              final types = typeSnap.data ?? const <Map<String, dynamic>>[];
                              // NOTE: the "all" item must NOT use value null —
                              // PopupMenuButton reports a null pick as a
                              // dismissal and onSelected never fires, so
                              // "All document types" would silently do nothing.
                              // -1 is the sentinel for "no type filter".
                              return PopupMenuButton<int>(
                                enabled: types.isNotEmpty,
                                tooltip: 'Filter by document type',
                                onSelected: (id) {
                                  final realId = id == -1 ? null : id;
                                  final match = types.where((e) => e['id'] == realId);
                                  setState(() {
                                    docTypeId = realId;
                                    docTypeName = realId == null
                                        ? 'All document types'
                                        : '${match.isEmpty ? 'Type' : match.first['name']}';
                                    _resetPage();
                                  });
                                  _reload();
                                },
                                itemBuilder: (_) => [
                                  const PopupMenuItem<int>(
                                    value: -1,
                                    child: Text('All document types',
                                        style: TextStyle(fontSize: AppTokens.fsSmall)),
                                  ),
                                  for (final t in types)
                                    PopupMenuItem<int>(
                                      value: t['id'] as int,
                                      child: Text('${t['name']}',
                                          style: const TextStyle(fontSize: AppTokens.fsSmall)),
                                    ),
                                ],
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  // 44px tall, like every other toolbar control:
                                  // at 40 this filter was the shortest thing in
                                  // the row and the easiest to miss.
                                  constraints: const BoxConstraints(
                                      minHeight: AppTokens.minTapTarget),
                                  decoration: BoxDecoration(
                                    color: docTypeId != null ? c.primarySoft : Colors.transparent,
                                    border: Border.all(
                                        color: docTypeId != null
                                            ? c.primary
                                            : c.border),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    children: [
                                      Text(docTypeName,
                                          style: TextStyle(
                                              fontSize: AppTokens.fsMeta,
                                              fontWeight: docTypeId != null
                                                  ? FontWeight.w700
                                                  : FontWeight.w400,
                                              color: docTypeId != null
                                                  ? c.primary
                                                  : c.muted)),
                                      const SizedBox(width: 16),
                                      Icon(Icons.expand_more,
                                          size: 18,
                                          color: docTypeId != null
                                              ? c.primary
                                              : c.muted),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    if (data.items.isEmpty)
                      EmptyState(
                        icon: Icons.search_off_outlined,
                        // The resident list says the same two sentences for the
                        // same two situations (see [EmptyCopy]).
                        text: hasActiveFilters
                            ? EmptyCopy.noMatch
                            : EmptyCopy.nothingYet,
                        // A filtered miss needs a way out of the filter; an empty
                        // unfiltered queue is already good news and needs none.
                        action: hasActiveFilters
                            ? FigmaTextButton(
                                label: EmptyCopy.clearSearchAndFilters,
                                onTap: () {
                                  searchCtl.clear();
                                  setState(() {
                                    search = '';
                                    filter = 'All';
                                    docTypeId = null;
                                    _resetPage();
                                  });
                                  _reload();
                                },
                              )
                            : null,
                      )
                    else
                      StaffTable(
                        rows: data.items,
                        onOpen: (id) => widget.onNavigate('review', requestId: id),
                      ),
                    // pagination
                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 15, 18, 15),
                      decoration: BoxDecoration(
                        border: Border(top: BorderSide(color: c.border)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Showing $from–$to of ${data.total} requests',
                              style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
                          Row(
                            children: [
                              _pgBtn(Icons.chevron_left, data.page > 1, () {
                                setState(() => page = data.page - 1);
                                _reload();
                              }, null, semanticLabel: 'Previous page'),
                              for (final n in pageNums)
                                _pgBtn(null, true, n == data.page
                                    ? null
                                    : () {
                                        setState(() => page = n);
                                        _reload();
                                      }, '$n',
                                    active: n == data.page,
                                    semanticLabel: 'Page $n'),
                              _pgBtn(Icons.chevron_right, data.page < data.pages, () {
                                setState(() => page = data.page + 1);
                                _reload();
                              }, null, semanticLabel: 'Next page'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
        ), // SingleChildScrollView
      ), // RefreshIndicator
    );
  }

  Widget _pgBtn(IconData? icon, bool enabled, VoidCallback? onTap, String? label,
      {bool active = false, String? semanticLabel}) {
    final c = AppColors.of(context);
    return GestureDetector(
      onTap: enabled ? onTap : null,
      // Icon-only pager buttons are meaningless to a screen reader without
      // a label; numbered buttons fall through to their text.
      child: Semantics(
        button: enabled,
        label: semanticLabel,
        child: Container(
        // 44×44 pager buttons (matches the resident list pager).
        width: 44,
        height: 44,
        margin: const EdgeInsets.only(left: 4),
        decoration: BoxDecoration(
          // primaryFill, not primary: the active pill carries white text, and
          // dark mode's primary is a *light* indigo that white would vanish on.
          color: active ? c.primaryFill : c.surface,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: active ? c.primaryFill : c.border),
        ),
        alignment: Alignment.center,
        child: icon != null
            ? Icon(icon, size: 16, color: enabled ? c.muted : c.mutedSoft)
            : Text(label!,
                style: TextStyle(
                    fontSize: AppTokens.fsMeta, color: active ? c.onBrand : c.muted, fontWeight: FontWeight.w700)),
      ),
      ),
    );
  }
}

class _QueuePage {
  _QueuePage(this.items, this.total, this.pages, this.page);
  final List<Map<String, dynamic>> items;
  final int total;
  final int pages;
  final int page;
}

// ── Review ────────────────────────────────────────────────
class StaffReviewPage extends StatefulWidget {
  const StaffReviewPage(
      {super.key,
      required this.api,
      required this.requestId,
      required this.onNavigate,
      this.refreshTick = 0});
  final ApiClient api;
  final int requestId;
  final StaffNav onNavigate;
  final int refreshTick;

  @override
  State<StaffReviewPage> createState() => _StaffReviewPageState();
}

class _StaffReviewPageState extends State<StaffReviewPage> {
  late Future<_Review> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(covariant StaffReviewPage old) {
    super.didUpdateWidget(old);
    // Header changed the status via its shortcut (or another request was
    // opened in the same widget) — reload so buttons reflect the new state.
    if (old.requestId != widget.requestId ||
        old.refreshTick != widget.refreshTick) {
      setState(() {
        _future = _load();
      });
    }
  }

  Future<_Review> _load() async {
    final id = widget.requestId;
    final detail = await fetch('/api/requests/$id', () => widget.api.get('/api/requests/$id'));
    final history = await fetch(
      '/api/requests/$id/history',
      () => widget.api.get('/api/requests/$id/history'),
    );
    Map<String, dynamic>? resident;
    try {
      final rid = (detail['data'] as Map)['resident']?['id'];
      if (rid != null) {
        final prof = await fetch(
          '/api/staff/residents/$rid',
          () => widget.api.get('/api/staff/residents/$rid'),
        );
        resident = Map<String, dynamic>.from(prof['data'] as Map);
      }
    } catch (_) {}
    return _Review(
      Map<String, dynamic>.from(detail['data'] as Map),
      List<Map<String, dynamic>>.from(history['data'] as List),
      resident,
    );
  }

  void _reload() => setState(() {
        _future = _load();
      });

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

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Review>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
                staffGutter(context), 20, staffGutter(context), 42),
            child: const Column(
              children: [
                ShimmerCard(height: 140, radius: 28),
                SizedBox(height: 17),
                ShimmerCard(height: 260, radius: 28),
              ],
            ),
          );
        }
        if (snap.hasError || !snap.hasData) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(38),
            child: LoadError(message: 'Could not load this request.', onRetry: _reload),
          );
        }
        return _content(context, snap.data!);
      },
    );
  }

  Widget _content(BuildContext context, _Review r) {
    final req = r.detail;
    final nodes = buildTimelineNodes(req, r.history,
        labels: StatusLabels.fromRequest(req));
    return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              staffGutter(context), 26, staffGutter(context), 42),
          child: LayoutBuilder(
            builder: (context, box) {
              final c = AppColors.of(context);
              final wide = box.maxWidth > 900;
              final atts = List<Map<String, dynamic>>.from((req['attachments'] as List?) ?? []);
              final main = Column(
                children: [
                  Panel(
                    title: 'Request information',
                    subtitle: 'Submitted ${_shortDate('${req['created_at'] ?? ''}')} at ${_shortTime('${req['created_at'] ?? ''}')}',
                    child: Padding(
                      padding: const EdgeInsets.all(21),
                      child: Wrap(
                        spacing: 23,
                        runSpacing: 23,
                        children: [
                          _Info('Purpose', '${req['purpose']}'),
                          _Info('Document type', '${req['document_type'] ?? '-'}'),
                          _Info('Request type', '${req['request_type'] ?? '-'}'),
                          const _Info('Processing fee', 'To be confirmed'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 17),
                  Panel(
                    title: 'Attachments',
                    subtitle: '${atts.length} file${atts.length == 1 ? '' : 's'} uploaded by resident',
                    child: atts.isEmpty
                        ? Padding(
                            padding: EdgeInsets.all(20),
                            child: Text('No attachments.',
                                style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
                          )
                        : Column(
                            children: [for (final a in atts) _file(a)],
                          ),
                  ),
                  const SizedBox(height: 17),
                  // Internal remarks live in the status-history timeline
                  // (remarks are saved with each review action) — no
                  // separate notes endpoint exists, so no dead editor here.
                ],
              );
              final side = Column(
                children: [
                  Panel(
                    title: 'Resident',
                    action: GestureDetector(
                      onTap: r.profile != null
                          ? () => widget.onNavigate('resident-detail',
                              residentId: r.profile!['id'] as int)
                          : null,
                      // The link is ~18px of ink — pad the hit area to 44px
                      // and make the whole box tappable, not just the text.
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: 4, vertical: 13),
                        child: Text('View profile',
                            style: TextStyle(
                                fontSize: AppTokens.fsSmall,
                                fontWeight: FontWeight.w700,
                                color: c.primary)),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(18),
                          child: Row(
                            children: [
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: c.primarySoft,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                alignment: Alignment.center,
                                child: Text(_initials(_residentName(req)),
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                        color: c.primaryDark)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(_residentName(req),
                                        style: const TextStyle(
                                            fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                                    Text(_sinceLabel(r.profile?['created_at']),
                                        style: TextStyle(fontSize: AppTokens.fsEyebrow, color: c.muted)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 0, 18, 9),
                          child: Column(
                            children: [
                              _contactRow(Icons.mail_outline, 'Email',
                                  '${(r.profile?['email'] ?? (req['resident'] is Map ? req['resident']['email'] : '')) ?? ''}'),
                              _contactRow(Icons.phone_outlined, 'Phone',
                                  '${r.profile?['contact_number'] ?? '-'}'),
                              _contactRow(Icons.home_outlined, 'Address',
                                  '${r.profile?['address'] ?? '-'}'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 17),
                  Panel(
                    title: 'Status history',
                    subtitle: 'Full journey — upcoming stages included',
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (nodes.isEmpty)
                            Text('No history yet.',
                                style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted))
                          else
                            for (int i = 0; i < nodes.length; i++)
                              TimelineNodeRow(nodes[i], i == nodes.length - 1),
                        ],
                      ),
                    ),
                  ),
                ],
              );
              if (!wide) {
                return Column(children: [main, const SizedBox(height: 17), side]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 17, child: main),
                  const SizedBox(width: 18),
                  Expanded(flex: 7, child: side),
                ],
              );
            },
          ),
    );
  }

  Widget _contactRow(IconData icon, String small, String strong) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Icon(icon, color: c.primary, size: 20),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(small, style: TextStyle(fontSize: AppTokens.fsEyebrow, color: c.muted)),
                const SizedBox(height: 2),
                Text(strong.isEmpty ? '-' : strong,
                    style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _residentName(Map<String, dynamic> req) {
    final res = req['resident'];
    if (res is Map) {
      final name = res['full_name'];
      if (name != null && '$name'.isNotEmpty) return '$name';
    }
    return 'Resident';
  }

  String _initials(String name) => name
      .split(' ')
      .where((p) => p.isNotEmpty)
      .map((p) => p[0])
      .take(2)
      .join()
      .toUpperCase();

  String _shortDate(String iso) {
    final d = parseServerStamp(iso);
    if (d == null) return iso.isEmpty ? '-' : iso;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  /// Real join date from the resident profile — never a hardcoded string.
  String _sinceLabel(dynamic iso) {
    final d = parseServerStamp('$iso');
    if (d == null) return 'Resident';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return 'Resident since ${months[d.month - 1]} ${d.year}';
  }

  String _shortTime(String iso) {
    final d = parseServerStamp(iso);
    if (d == null) return '-';
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    final ap = d.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $ap';
  }

  Widget _file(Map<String, dynamic> a) {
    final c = AppColors.of(context);
    final name = '${a['file_name']}';
    final pdf = name.toLowerCase().endsWith('.pdf');
    final kb = ((a['size_bytes'] ?? 0) as int) / 1024;
    final meta = pdf ? 'PDF · ${kb.toStringAsFixed(0)} KB' : 'Image · ${kb.toStringAsFixed(0)} KB';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 13),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: pdf ? c.redSoft : c.primarySoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(pdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
                color: pdf ? c.red : c.primary, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: TextStyle(fontSize: AppTokens.fsMeta, fontWeight: FontWeight.w700)),
                Text(meta, style: TextStyle(fontSize: AppTokens.fsEyebrow, color: c.muted)),
              ],
            ),
          ),
          FlowButton(label: 'View', ghost: true, icon: Icons.visibility, onTap: () => _download(a)),
        ],
      ),
    );
  }
}

class _Review {
  _Review(this.detail, this.history, this.profile);
  final Map<String, dynamic> detail;
  final List<Map<String, dynamic>> history;
  final Map<String, dynamic>? profile;
}

class _Info extends StatelessWidget {
  const _Info(this.small, this.strong);
  final String small;
  final String strong;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return SizedBox(
      width: 200,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(small, style: TextStyle(fontSize: AppTokens.fsEyebrow, color: c.muted)),
          const SizedBox(height: 4),
          Text(strong, style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// ── Notifications ─────────────────────────────────────────
/// Staff inbox over the same `/api/notifications` feed as resident.
/// Staff accounts rarely have rows (the backend notifies residents), so the
/// empty state is a first-class citizen. Tapping an item marks it read and
/// jumps to the request review when the notification carries one.
class StaffNotificationsPage extends StatefulWidget {
  const StaffNotificationsPage(
      {super.key, required this.api, required this.onNavigate, required this.onBack});
  final ApiClient api;
  final StaffNav onNavigate;
  final VoidCallback onBack;

  @override
  State<StaffNotificationsPage> createState() => _StaffNotificationsPageState();
}

class _StaffNotificationsPageState extends State<StaffNotificationsPage> {
  late Future<_StaffNotifs> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_StaffNotifs> _load() async {
    final res = await fetch(
        '/api/notifications', () => widget.api.get('/api/notifications'));
    final data = Map<String, dynamic>.from(res['data'] as Map);
    return _StaffNotifs(
      List<Map<String, dynamic>>.from(data['items'] as List),
      data['unread_count'] as int? ?? 0,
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
    if (rid != null && mounted) {
      widget.onNavigate('review', requestId: rid as int);
    }
  }

  bool _markingAll = false;

  Future<void> _markAll() async {
    if (_markingAll) return;
    setState(() => _markingAll = true);
    try {
      await widget.api.post('/api/notifications/read-all', {});
      invalidateApiCache('/api/notifications');
      if (mounted) {
        setState(() {
          _future = _load();
        });
      }
    } on ApiException catch (e) {
      _markAllFailed(e.message);
    } catch (_) {
      // A silent catch made a failed mark-all look exactly like a successful
      // one that happened to leave the rows unread.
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
    return FutureBuilder<_StaffNotifs>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
                staffGutter(context), 26, staffGutter(context), 42),
            child: const Column(
              children: [
                ShimmerCard(height: 120, radius: 24),
                SizedBox(height: 14),
                ShimmerCard(height: 120, radius: 24),
              ],
            ),
          );
        }
        if (snap.hasError || !snap.hasData) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(38),
            child: LoadError(
              message: 'Could not load notifications.',
              onRetry: () => setState(() => _future = _load()),
            ),
          );
        }
        final items = snap.data!.items;
        final unread = snap.data!.unread;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              staffGutter(context), 26, staffGutter(context), 42),
          child: Panel(
            title: 'Inbox',
            subtitle: items.isEmpty
                ? 'Updates for your staff account'
                : (unread > 0 ? '$unread unread' : 'All caught up'),
            action: unread > 0
                ? FigmaTextButton(
                    label: 'Mark all as read',
                    onTap: _markingAll ? null : _markAll)
                : null,
            child: items.isEmpty
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: EmptyState(
                      icon: Icons.notifications_outlined,
                      text: EmptyCopy.nothingYet,
                    ),
                  )
                : Column(
                    children: [
                      for (int i = 0; i < items.length; i++)
                        _row(items[i], i == items.length - 1),
                    ],
                  ),
          ),
        );
      },
    );
  }

  Widget _row(Map<String, dynamic> n, bool last) {
    final c = AppColors.of(context);
    final unread = n['is_read'] != true;
    final completed = ('${n['title']}'.toLowerCase().contains('complet') ||
        '${n['body']}'.toLowerCase().contains('complet'));
    final when = formatTimelineDateTime('${n['created_at'] ?? ''}');
    return GestureDetector(
      onTap: () => _open(n),
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        decoration: BoxDecoration(
          border: last
              ? null
              : Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: completed ? c.greenSoft : c.primarySoft,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Icon(
                  completed ? Icons.task_alt : Icons.manage_search,
                  color: completed ? c.green : c.primary,
                  size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${n['title']}',
                      style: const TextStyle(
                          fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text('${n['body']}',
                        style: TextStyle(
                            fontSize: AppTokens.fsSmall, color: c.muted, height: 1.5)),
                  ),
                  if (when.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(when,
                          style: TextStyle(
                              fontSize: AppTokens.fsEyebrow, color: c.muted)),
                    ),
                ],
              ),
            ),
            if (unread)
              Container(
                  width: 7,
                  height: 7,
                  margin: EdgeInsets.only(top: 6, left: 8),
                  decoration: BoxDecoration(
                      color: c.accent, shape: BoxShape.circle)),
          ],
        ),
      ),
    );
  }
}

class _StaffNotifs {
  _StaffNotifs(this.items, this.unread);
  final List<Map<String, dynamic>> items;
  final int unread;
}
