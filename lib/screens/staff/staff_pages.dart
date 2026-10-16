// Staff Overview + Request queue + Review — all backed by the live API.
import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/file_download.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import 'staff_app.dart';
import 'staff_chrome.dart';

/// Client-side mirror of the backend transition map (models.VALID_TRANSITIONS).
/// The backend still enforces every rule — this only decides which buttons show.
const _nextSteps = {
  'Submitted': ['Under Review', 'Cancelled'],
  'Under Review': ['Needs Correction', 'Processing', 'Rejected'],
  'Needs Correction': ['Under Review', 'Cancelled'],
  'Processing': ['Ready for Pickup', 'Needs Correction'],
  'Ready for Pickup': ['Completed', 'Needs Correction'],
  'Completed': <String>[],
  'Rejected': <String>[],
  'Cancelled': <String>[],
};
const _remarksRequired = {'Needs Correction', 'Rejected'};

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
    final res = await widget.api.get('/api/requests', query: query);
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
    final recentRes = await widget.api
        .get('/api/requests', query: {'per_page': '5'}) as Map<String, dynamic>;
    final recent = List<Map<String, dynamic>>.from(
        (recentRes['data'] as Map)['items'] as List);
    final sampleRes = await widget.api
        .get('/api/requests', query: {'per_page': '100'}) as Map<String, dynamic>;
    final sample = List<Map<String, dynamic>>.from(
        (sampleRes['data'] as Map)['items'] as List);
    final byType = <String, int>{};
    for (final r in sample) {
      final t = '${r['document_type'] ?? 'Other'}';
      byType[t] = (byType[t] ?? 0) + 1;
    }
    final top = byType.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return _Overview(counts, recent, top.take(3).toList(), counts[4]);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Overview>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError || !snap.hasData) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(38),
            child: LoadError(
              message: 'Could not load the overview. Check the API connection.',
              onRetry: () => setState(() => _future = _load()),
            ),
          );
        }
        return _content(snap.data!);
      },
    );
  }

  Widget _content(_Overview data) {
    final metrics = [
      (Icons.inbox_outlined, 'New submitted', '${data.counts[0]}',
          '${data.counts[0]} waiting'),
      (Icons.manage_search_outlined, 'Under review', '${data.counts[1]}',
          'in triage'),
      (Icons.pending_actions_outlined, 'Processing', '${data.counts[2]}',
          'in progress'),
      (Icons.inventory_2_outlined, 'Ready for pickup', '${data.counts[3]}',
          'awaiting residents'),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(38, 30, 38, 30),
      child: SoftRise(
        child: Column(
          children: [
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                crossAxisSpacing: 18,
                mainAxisSpacing: 18,
                mainAxisExtent: 150,
              ),
              itemCount: 4,
              itemBuilder: (_, i) {
                final m = metrics[i];
                return Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: AppTokens.primarySoft,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(m.$1,
                                color: AppTokens.primary),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppTokens.greenSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(m.$4,
                                style: const TextStyle(
                                    fontSize: 9,
                                    color: AppTokens.green)),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(m.$3,
                          style: const TextStyle(
                              fontSize: 27,
                              fontWeight: FontWeight.w800)),
                      Text(m.$2,
                          style: const TextStyle(
                              fontSize: 11, color: AppTokens.muted)),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, c) {
                final wide = c.maxWidth > 900;
                final table = Panel(
                  title: 'Outstanding requests',
                  subtitle:
                      'Requests that need your team\u2019s attention',
                  action: FlowButton(
                      label: 'View all',
                      icon: Icons.arrow_forward,
                      secondary: true,
                      onTap: () => widget.onNavigate('requests')),
                  child: data.recent.isEmpty
                      ? const EmptyState(
                          icon: Icons.inbox_outlined,
                          text: 'Queue is clear. Nice work.')
                      : StaffTable(
                          rows: data.recent,
                          onOpen: (id) =>
                              widget.onNavigate('review', requestId: id),
                        ),
                );
                final total = data.total == 0 ? 1 : data.total;
                final types = Panel(
                  title: 'Requests by type',
                  subtitle: 'Recent sample (up to 100)',
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                    child: Column(
                      children: [
                        for (final t in data.topTypes)
                          Padding(
                            padding:
                                const EdgeInsets.only(top: 14),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(t.key,
                                        style: const TextStyle(
                                            fontSize: 10)),
                                    Text('${t.value}',
                                        style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700)),
                                  ],
                                ),
                                const SizedBox(height: 7),
                                ClipRRect(
                                  borderRadius:
                                      BorderRadius.circular(5),
                                  child: LinearProgressIndicator(
                                    value: (t.value / total).clamp(0.0, 1.0),
                                    minHeight: 6,
                                    backgroundColor:
                                        const Color(0xFFEDF1F5),
                                    color: AppTokens.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Container(
                          margin:
                              const EdgeInsets.only(top: 18),
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: AppTokens.primarySoft,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: Row(
                            mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.trending_up,
                                      size: 16,
                                      color: AppTokens.primaryDark),
                                  SizedBox(width: 5),
                                  Text('Total requests',
                                      style: TextStyle(
                                          fontSize: 10,
                                          color:
                                              AppTokens.primaryDark)),
                                ],
                              ),
                              Text('${data.total} requests',
                                  style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color:
                                          AppTokens.primaryDark)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
                if (!wide) return Column(children: [table]);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 22, child: table),
                    const SizedBox(width: 16),
                    Expanded(flex: 8, child: types),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Overview {
  _Overview(this.counts, this.recent, this.topTypes, this.total);
  final List<int> counts;
  final List<Map<String, dynamic>> recent;
  final List<MapEntry<String, int>> topTypes;
  final int total;
}

const _queueFilters = [
  'All',
  'Submitted',
  'Under Review',
  'Needs Correction',
  'Processing',
  'Ready for Pickup',
  'Completed',
  'Rejected',
  'Cancelled',
];

class StaffRequestsPage extends StatefulWidget {
  const StaffRequestsPage(
      {super.key, required this.api, required this.onNavigate});
  final ApiClient api;
  final StaffNav onNavigate;

  @override
  State<StaffRequestsPage> createState() => _StaffRequestsPageState();
}

class _StaffRequestsPageState extends State<StaffRequestsPage> {
  String filter = 'All';
  String search = '';
  int page = 1;
  final searchCtl = TextEditingController();
  late Future<_QueuePage> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    searchCtl.dispose();
    super.dispose();
  }

  Future<_QueuePage> _load() async {
    final query = <String, String>{'per_page': '10', 'page': '$page'};
    if (filter != 'All') query['status'] = filter;
    if (search.isNotEmpty) query['search'] = search;
    final res = await widget.api.get('/api/requests', query: query);
    final data = Map<String, dynamic>.from(res['data'] as Map);
    return _QueuePage(
      List<Map<String, dynamic>>.from(data['items'] as List),
      data['total'] as int,
      data['pages'] as int,
      data['page'] as int,
    );
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(38, 24, 38, 30),
      child: Column(
        children: [
          TextField(
            controller: searchCtl,
            decoration: const InputDecoration(
              hintText: 'Search reference, purpose, resident name or email',
              prefixIcon: Icon(Icons.search),
            ),
            onSubmitted: (v) {
              search = v.trim();
              page = 1;
              _reload();
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final t in _queueFilters)
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              filter = t;
                              page = 1;
                            });
                            _reload();
                          },
                          child: Container(
                            padding:
                                const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 10),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: filter == t
                                      ? AppTokens.primary
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                            ),
                            child: Text(t,
                                style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: filter == t
                                        ? FontWeight.w800
                                        : FontWeight.w400,
                                    color: filter == t
                                        ? AppTokens.primary
                                        : AppTokens.muted)),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FutureBuilder<_QueuePage>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Panel(
                  title: 'Requests',
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                );
              }
              if (snap.hasError || !snap.hasData) {
                return Panel(
                  title: 'Requests',
                  child: LoadError(
                    message: 'Could not load the queue.',
                    onRetry: _reload,
                  ),
                );
              }
              final data = snap.data!;
              final from = data.total == 0
                  ? 0
                  : (data.page - 1) * 10 + 1;
              final to = ((data.page - 1) * 10 + data.items.length);
              return Panel(
                title: 'Requests',
                subtitle: 'Showing $from\u2013$to of ${data.total} requests',
                child: Column(
                  children: [
                    if (data.items.isEmpty)
                      const EmptyState(
                          icon: Icons.search_off_outlined,
                          text: 'No requests match this filter.')
                    else
                      StaffTable(
                        rows: data.items,
                        onOpen: (id) =>
                            widget.onNavigate('review', requestId: id),
                      ),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: const BoxDecoration(
                        border: Border(
                            top: BorderSide(
                                color: AppTokens.border)),
                      ),
                      child: Row(
                        mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                              'Page ${data.page} of ${data.pages} \u00b7 ${data.total} total',
                              style: const TextStyle(
                                  fontSize: 10,
                                  color: AppTokens.muted)),
                          Row(
                            children: [
                              _pageBtn('<', data.page > 1, () {
                                setState(() => page = data.page - 1);
                                _reload();
                              }),
                              _pageBtn('${data.page}', true, null),
                              _pageBtn(
                                  '>', data.page < data.pages, () {
                                setState(() => page = data.page + 1);
                                _reload();
                              }),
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
      ),
    );
  }

  Widget _pageBtn(String label, bool enabled, VoidCallback? onTap) {
    final active = label == '$page' || (int.tryParse(label) == null && false);
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 29,
        height: 29,
        margin: const EdgeInsets.only(left: 4),
        decoration: BoxDecoration(
          color: active
              ? AppTokens.primary
              : enabled
                  ? const Color(0xFFF6F4F7)
                  : const Color(0xFFEFF1F4),
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.center,
        child: Text(label,
            style: TextStyle(
                fontSize: 10,
                color: active
                    ? Colors.white
                    : enabled
                        ? AppTokens.muted
                        : const Color(0xFFB7BFC8))),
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

class StaffReviewPage extends StatefulWidget {
  const StaffReviewPage(
      {super.key,
      required this.api,
      required this.requestId,
      required this.onNavigate});
  final ApiClient api;
  final int requestId;
  final StaffNav onNavigate;

  @override
  State<StaffReviewPage> createState() => _StaffReviewPageState();
}

class _StaffReviewPageState extends State<StaffReviewPage> {
  late Future<_Review> _future;
  String notice = '';
  bool acting = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_Review> _load() async {
    final detail =
        await widget.api.get('/api/requests/${widget.requestId}');
    final history =
        await widget.api.get('/api/requests/${widget.requestId}/history');
    Map<String, dynamic>? resident;
    try {
      final id = (detail['data'] as Map)['resident']?['id'];
      if (id != null) {
        final prof = await widget.api.get('/api/staff/residents/$id');
        resident = Map<String, dynamic>.from(prof['data'] as Map);
      }
    } catch (_) {}
    return _Review(
      Map<String, dynamic>.from(detail['data'] as Map),
      List<Map<String, dynamic>>.from(history['data'] as List),
      resident,
    );
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _act(String target) async {
    final remarksCtl = TextEditingController();
    final pickupCtl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Move to $target?'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: remarksCtl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: _remarksRequired.contains(target)
                      ? 'Remarks (required)'
                      : 'Remarks (optional)',
                  hintText: target == 'Needs Correction'
                      ? 'What must the resident fix?'
                      : target == 'Rejected'
                          ? 'Reason for rejection'
                          : 'Optional note for the record',
                ),
              ),
              if (target == 'Ready for Pickup') ...[
                const SizedBox(height: 12),
                TextField(
                  controller: pickupCtl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Pickup instructions (required)',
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
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Move to $target')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => acting = true);
    try {
      final payload = <String, dynamic>{'status': target};
      if (remarksCtl.text.trim().isNotEmpty) {
        payload['remarks'] = remarksCtl.text.trim();
      }
      if (target == 'Ready for Pickup') {
        payload['pickup_instructions'] = pickupCtl.text.trim();
      }
      await widget.api.patch('/api/requests/${widget.requestId}/status', payload);
      if (mounted) {
        setState(() {
          notice = 'Moved to $target. The resident was notified.';
          _future = _load();
        });
        Future.delayed(const Duration(seconds: 4), () {
          if (mounted) setState(() => notice = '');
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => acting = false);
    }
  }

  Future<void> _download(Map<String, dynamic> att) async {
    try {
      final bytes = await widget.api.downloadBytes(
          '/api/requests/${widget.requestId}/attachments/${att['id']}/download');
      final where = await saveBytes(bytes, '${att['file_name']}');
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(where)));
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Download failed on this device.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Review>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError || !snap.hasData) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(38),
            child: LoadError(
              message: 'Could not load this request.',
              onRetry: _reload,
            ),
          );
        }
        return _content(snap.data!);
      },
    );
  }

  Widget _content(_Review r) {
    final req = r.detail;
    final status = '${req['status']}';
    final next = _nextSteps[status] ?? const <String>[];
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(38, 20, 38, 30),
          child: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth > 900;
              final atts = List<Map<String, dynamic>>.from(
                  (req['attachments'] as List?) ?? []);
              final main = Column(
                children: [
                  Panel(
                    title: 'Request information',
                    subtitle:
                        'Submitted ${_shortDate('${req['created_at'] ?? ''}')} \u00b7 ${req['reference_number']}',
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Wrap(
                        spacing: 40,
                        runSpacing: 22,
                        children: [
                          _Info('Purpose', '${req['purpose']}'),
                          _Info('Document type',
                              '${req['document_type'] ?? '-'}'),
                          _Info('Request type',
                              '${req['request_type'] ?? '-'}'),
                          _Info('Processing fee', 'To be confirmed'),
                          if ((req['staff_remarks'] ?? '') != '')
                            _Info('Staff remarks',
                                '${req['staff_remarks']}'),
                          if ((req['pickup_instructions'] ?? '') != '')
                            _Info('Pickup instructions',
                                '${req['pickup_instructions']}'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Panel(
                    title: 'Attachments',
                    subtitle:
                        '${atts.length} file${atts.length == 1 ? '' : 's'} uploaded',
                    child: atts.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(20),
                            child: Text('No attachments.',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: AppTokens.muted)),
                          )
                        : Column(
                            children: [
                              for (final a in atts) _file(a),
                            ],
                          ),
                  ),
                  const SizedBox(height: 16),
                  Panel(
                    title: 'Review actions',
                    subtitle: acting
                        ? 'Updating status…'
                        : next.isEmpty
                            ? 'This request is ${status.toLowerCase()} — no further transitions.'
                            : 'Allowed from $status',
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: acting
                          ? const Center(
                              child: CircularProgressIndicator())
                          : Wrap(
                              spacing: 9,
                              runSpacing: 9,
                              children: [
                                for (final t in next)
                                  FlowButton(
                                    label: t,
                                    icon: _actionIcon(t),
                                    secondary: t == 'Needs Correction' ||
                                        t == 'Cancelled',
                                    danger: t == 'Rejected',
                                    onTap: () => _act(t),
                                  ),
                              ],
                            ),
                    ),
                  ),
                ],
              );
              final side = Column(
                children: [
                  Panel(
                    title: 'Resident',
                    subtitle: null,
                    child: Padding(
                      padding: const EdgeInsets.all(17),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 20,
                                backgroundColor:
                                    const Color(0xFFE3E0FF),
                                child: Text(
                                    _initials(_residentName(req)),
                                    style: const TextStyle(
                                        fontWeight:
                                            FontWeight.w800,
                                        color: AppTokens
                                            .primaryDark)),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(_residentName(req),
                                        style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight:
                                                FontWeight.w700)),
                                    Text(
                                        '${(r.profile?['email'] ?? req['resident']?['email']) ?? ''}',
                                        style: const TextStyle(
                                            fontSize: 9,
                                            color:
                                                AppTokens.muted)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _Info('Phone',
                              '${r.profile?['contact_number'] ?? '-'}'),
                          _Info('Address',
                              '${r.profile?['address'] ?? '-'}'),
                          const SizedBox(height: 8),
                          if (r.profile != null)
                            FlowButton(
                              label: 'Open resident profile',
                              icon: Icons.person_outline,
                              secondary: true,
                              onTap: () => widget.onNavigate(
                                  'resident-detail',
                                  residentId: r.profile!['id'] as int),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Panel(
                    title: 'Status history',
                    child: Padding(
                      padding: const EdgeInsets.all(17),
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          ApiStatusChip(status),
                          const SizedBox(height: 12),
                          for (int i = 0; i < r.history.length; i++)
                            _Hist(
                                i == r.history.length - 1,
                                r.history[i]['new_status'] ?? '',
                                '${r.history[i]['created_at'] ?? ''}',
                                r.history[i]['remarks']),
                        ],
                      ),
                    ),
                  ),
                ],
              );
              if (!wide) {
                return Column(
                    children: [main, const SizedBox(height: 16), side]);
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
        ),
        if (notice.isNotEmpty)
          Positioned(
            top: 18,
            right: 24,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTokens.greenSoft,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.check_circle,
                      color: AppTokens.green, size: 18),
                  const SizedBox(width: 8),
                  Text(notice,
                      style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTokens.green)),
                ],
              ),
            ),
          ),
      ],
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
    final d = DateTime.tryParse(iso);
    if (d == null) return iso.isEmpty ? '-' : iso;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }

  IconData _actionIcon(String target) {
    switch (target) {
      case 'Under Review':
        return Icons.search;
      case 'Processing':
        return Icons.play_arrow;
      case 'Needs Correction':
        return Icons.rate_review_outlined;
      case 'Rejected':
        return Icons.block_outlined;
      case 'Ready for Pickup':
        return Icons.inventory_2_outlined;
      case 'Completed':
        return Icons.check_circle_outline;
      default:
        return Icons.cancel_outlined;
    }
  }

  Widget _file(Map<String, dynamic> a) {
    final name = '${a['file_name']}';
    final pdf = name.toLowerCase().endsWith('.pdf');
    final kb = ((a['size_bytes'] ?? 0) as int) / 1024;
    final meta = pdf
        ? 'PDF \u00b7 ${kb.toStringAsFixed(0)} KB'
        : 'Image \u00b7 ${kb.toStringAsFixed(0)} KB';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTokens.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: pdf ? AppTokens.redSoft : AppTokens.primarySoft,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
                pdf
                    ? Icons.picture_as_pdf_outlined
                    : Icons.image_outlined,
                color: pdf ? AppTokens.red : AppTokens.primary,
                size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: const TextStyle(
                        fontSize: 10, fontWeight: FontWeight.w700)),
                Text(meta,
                    style: const TextStyle(
                        fontSize: 9, color: AppTokens.muted)),
              ],
            ),
          ),
          FlowButton(
              label: 'Download',
              icon: Icons.download_outlined,
              ghost: true,
              onTap: () => _download(a)),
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
    return SizedBox(
      width: 200,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(small,
              style:
                  const TextStyle(fontSize: 9, color: AppTokens.muted)),
          const SizedBox(height: 4),
          Text(strong,
              style: const TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _Hist extends StatelessWidget {
  const _Hist(this.current, this.title, this.sub, this.note);
  final bool current;
  final String title;
  final String sub;
  final dynamic note;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: current ? AppTokens.primary : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: AppTokens.primary, width: 2),
            ),
            child: Icon(current ? Icons.search : Icons.check,
                size: 14,
                color:
                    current ? Colors.white : AppTokens.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700)),
                Text(sub,
                    style: const TextStyle(
                        fontSize: 9, color: AppTokens.muted)),
                if (note != null && '$note'.isNotEmpty)
                  Text('$note',
                      style: const TextStyle(
                          fontSize: 10, color: AppTokens.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
