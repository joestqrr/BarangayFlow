// Staff management screens on the live API: resident lookup, document-type
// catalog (admin edits), staff provisioning (admin), audit logs (admin),
// reports aggregates, and the staff account panel.
import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import 'staff_app.dart';
import 'staff_chrome.dart';

String shortDate(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso.isEmpty ? '-' : iso;
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];
  return '${months[d.month - 1]} ${d.day}, ${d.year}';
}

class _AdminOnly extends StatelessWidget {
  const _AdminOnly({required this.what});
  final String what;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.all(38),
        padding:
            const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: AppTokens.primarySoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(Icons.admin_panel_settings_outlined,
                  size: 32, color: AppTokens.primary),
            ),
            const SizedBox(height: 16),
            const Text('Admin only',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text('Only administrators can manage $what.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: AppTokens.muted)),
          ],
        ),
      ),
    );
  }
}

// ---------------- Residents ----------------

class ResidentsPage extends StatefulWidget {
  const ResidentsPage({super.key, required this.api, required this.onNavigate});
  final ApiClient api;
  final StaffNav onNavigate;

  @override
  State<ResidentsPage> createState() => _ResidentsPageState();
}

class _ResidentsPageState extends State<ResidentsPage> {
  String search = '';
  int page = 1;
  final searchCtl = TextEditingController();
  late Future<_ResidentPage> _future;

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

  Future<_ResidentPage> _load() async {
    final query = <String, String>{'per_page': '10', 'page': '$page'};
    if (search.isNotEmpty) query['search'] = search;
    final res = await widget.api.get('/api/staff/residents', query: query);
    final data = Map<String, dynamic>.from(res['data'] as Map);
    return _ResidentPage(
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
              hintText: 'Search name, email, or contact number',
              prefixIcon: Icon(Icons.search),
            ),
            onSubmitted: (v) {
              search = v.trim();
              page = 1;
              _reload();
            },
          ),
          const SizedBox(height: 16),
          FutureBuilder<_ResidentPage>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Panel(
                  title: 'Residents',
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                );
              }
              if (snap.hasError || !snap.hasData) {
                return Panel(
                  title: 'Residents',
                  child: LoadError(
                    message: 'Could not load residents.',
                    onRetry: _reload,
                  ),
                );
              }
              final data = snap.data!;
              return Panel(
                title: 'Residents',
                subtitle:
                    '${data.total} registered resident${data.total == 1 ? '' : 's'}',
                child: Column(
                  children: [
                    if (data.items.isEmpty)
                      const EmptyState(
                          icon: Icons.groups_outlined,
                          text: 'No residents match this search.')
                    else
                      for (final r in data.items)
                        _row(r),
                    _pager(data),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _row(Map<String, dynamic> r) {
    final name = '${r['full_name'] ?? 'Unnamed'}';
    return GestureDetector(
      onTap: () =>
          widget.onNavigate('resident-detail', residentId: r['id'] as int),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppTokens.border)),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: const Color(0xFFE3E0FF),
              child: Text(
                  name.split(' ').where((p) => p.isNotEmpty).map((p) => p[0]).take(2).join().toUpperCase(),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      color: AppTokens.primaryDark)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700)),
                  Text('${r['email'] ?? ''}',
                      style: const TextStyle(
                          fontSize: 10, color: AppTokens.muted)),
                ],
              ),
            ),
            Text('${r['contact_number'] ?? ''}',
                style:
                    const TextStyle(fontSize: 10, color: AppTokens.muted)),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right, color: Color(0xFF8A96A2)),
          ],
        ),
      ),
    );
  }

  Widget _pager(_ResidentPage data) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: AppTokens.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('Page ${data.page} of ${data.pages} \u00b7 ${data.total} total',
              style:
                  const TextStyle(fontSize: 10, color: AppTokens.muted)),
          Row(
            children: [
              OutlinedButton(
                onPressed: data.page > 1
                    ? () {
                        setState(() => page = data.page - 1);
                        _reload();
                      }
                    : null,
                child: const Text('<'),
              ),
              const SizedBox(width: 6),
              OutlinedButton(
                onPressed: data.page < data.pages
                    ? () {
                        setState(() => page = data.page + 1);
                        _reload();
                      }
                    : null,
                child: const Text('>'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ResidentPage {
  _ResidentPage(this.items, this.total, this.pages, this.page);
  final List<Map<String, dynamic>> items;
  final int total;
  final int pages;
  final int page;
}

class ResidentDetailPage extends StatefulWidget {
  const ResidentDetailPage(
      {super.key,
      required this.api,
      required this.residentId,
      required this.onNavigate});
  final ApiClient api;
  final int residentId;
  final StaffNav onNavigate;

  @override
  State<ResidentDetailPage> createState() => _ResidentDetailPageState();
}

class _ResidentDetailPageState extends State<ResidentDetailPage> {
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final res = await widget.api.get('/api/staff/residents/${widget.residentId}');
    return Map<String, dynamic>.from(res['data'] as Map);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snap.hasError || !snap.hasData) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(38),
            child: LoadError(
              message: 'Could not load this resident.',
              onRetry: () => setState(() => _future = _load()),
            ),
          );
        }
        final r = snap.data!;
        final reqs =
            List<Map<String, dynamic>>.from(r['requests'] as List? ?? []);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(38, 20, 38, 30),
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: FlowButton(
                  label: 'Back to residents',
                  icon: Icons.arrow_back,
                  secondary: true,
                  onTap: () => widget.onNavigate('residents'),
                ),
              ),
              const SizedBox(height: 14),
              Panel(
                title: '${r['full_name'] ?? 'Resident'}',
                subtitle: '${r['email'] ?? ''}',
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Wrap(
                    spacing: 40,
                    runSpacing: 22,
                    children: [
                      _kv('Contact', '${r['contact_number'] ?? '-'}'),
                      _kv('Address', '${r['address'] ?? '-'}'),
                      _kv('Total requests', '${r['request_total'] ?? 0}'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Panel(
                title: 'Recent requests',
                subtitle: 'Tap a row to open it for review',
                child: reqs.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('No requests yet.',
                            style: TextStyle(
                                fontSize: 11, color: AppTokens.muted)),
                      )
                    : Column(
                        children: [
                          for (final q in reqs)
                            GestureDetector(
                              onTap: () => widget.onNavigate('review',
                                  requestId: q['id'] as int),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 18, vertical: 12),
                                decoration: const BoxDecoration(
                                  border: Border(
                                      bottom: BorderSide(
                                          color: AppTokens.border)),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                              '${q['reference_number']}',
                                              style: const TextStyle(
                                                  fontSize: 11,
                                                  fontWeight:
                                                      FontWeight.w700,
                                                  color: AppTokens
                                                      .primaryDark)),
                                          Text(
                                              '${q['document_type'] ?? '-'} \u00b7 ${shortDate('${q['updated_at'] ?? ''}')}',
                                              style: const TextStyle(
                                                  fontSize: 10,
                                                  color: AppTokens.muted)),
                                        ],
                                      ),
                                    ),
                                    ApiStatusChip('${q['status']}'),
                                    const SizedBox(width: 8),
                                    const Icon(Icons.chevron_right,
                                        color: Color(0xFF8A96A2)),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _kv(String small, String strong) => SizedBox(
        width: 220,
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

// ---------------- Documents ----------------

class DocumentsPage extends StatefulWidget {
  const DocumentsPage({super.key, required this.api, required this.isAdmin});
  final ApiClient api;
  final bool isAdmin;

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final res = await widget.api.get('/api/document-types');
    return List<Map<String, dynamic>>.from(res['data'] as List);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _dialog({Map<String, dynamic>? existing}) async {
    final nameCtl = TextEditingController(text: '${existing?['name'] ?? ''}');
    final descCtl =
        TextEditingController(text: '${existing?['description'] ?? ''}');
    final feeCtl =
        TextEditingController(text: '${existing?['fee_note'] ?? ''}');
    final procCtl = TextEditingController(
        text: '${existing?['processing_time_note'] ?? ''}');
    final pickupCtl =
        TextEditingController(text: '${existing?['pickup_note'] ?? ''}');
    String? error;
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Text(existing == null ? 'New document type' : 'Edit type'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                      controller: nameCtl,
                      decoration:
                          const InputDecoration(labelText: 'Name *')),
                  TextField(
                      controller: descCtl,
                      decoration:
                          const InputDecoration(labelText: 'Description')),
                  TextField(
                      controller: feeCtl,
                      decoration:
                          const InputDecoration(labelText: 'Fee note')),
                  TextField(
                      controller: procCtl,
                      decoration: const InputDecoration(
                          labelText: 'Processing time note')),
                  TextField(
                      controller: pickupCtl,
                      decoration: const InputDecoration(
                          labelText: 'Pickup note')),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(error!,
                        style: const TextStyle(
                            fontSize: 12, color: AppTokens.red)),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final payload = {
                  'name': nameCtl.text.trim(),
                  'description': descCtl.text.trim(),
                  'fee_note': feeCtl.text.trim(),
                  'processing_time_note': procCtl.text.trim(),
                  'pickup_note': pickupCtl.text.trim(),
                };
                try {
                  if (existing == null) {
                    await widget.api.post('/api/document-types', payload);
                  } else {
                    await widget.api.patch(
                        '/api/document-types/${existing['id']}', payload);
                  }
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on ApiException catch (e) {
                  setDlg(() => error = e.message);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true && mounted) _reload();
  }

  Future<void> _toggle(Map<String, dynamic> doc, bool active) async {
    // Inactive types leave the catalog; the confirm keeps this deliberate.
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(active ? 'Activate type?' : 'Deactivate type?'),
        content: Text(active
            ? 'Residents will see ${doc['name']} again.'
            : '${doc['name']} will disappear from the resident catalog.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.api.patch(
          '/api/document-types/${doc['id']}', {'is_active': active});
      if (mounted) _reload();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(38, 24, 38, 30),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Panel(
              title: 'Document catalog',
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              ),
            );
          }
          if (snap.hasError || !snap.hasData) {
            return Panel(
              title: 'Document catalog',
              child: LoadError(
                message: 'Could not load document types.',
                onRetry: _reload,
              ),
            );
          }
          final docs = snap.data!;
          return Panel(
            title: 'Document catalog',
            subtitle: widget.isAdmin
                ? 'Admin: create, edit, or deactivate types'
                : 'Read-only for staff — only admins can change the catalog',
            action: widget.isAdmin
                ? FlowButton(
                    label: 'New type',
                    icon: Icons.add,
                    onTap: () => _dialog(),
                  )
                : null,
            child: Column(
              children: [
                for (final d in docs)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 14),
                    decoration: const BoxDecoration(
                      border: Border(
                          bottom: BorderSide(color: AppTokens.border)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: AppTokens.primarySoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                              Icons.verified_user_outlined,
                              color: AppTokens.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text('${d['name']}',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700)),
                              Text(
                                  '${d['description'] ?? ''} \u00b7 Fee: ${d['fee_note'] ?? '-'}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 10,
                                      color: AppTokens.muted)),
                            ],
                          ),
                        ),
                        if (widget.isAdmin) ...[
                          FlowButton(
                            label: 'Edit',
                            ghost: true,
                            onTap: () => _dialog(existing: d),
                          ),
                          const SizedBox(width: 4),
                          FlowButton(
                            label: 'Deactivate',
                            ghost: true,
                            onTap: () => _toggle(d, false),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------------- Staff management (admin) ----------------

class StaffManagePage extends StatefulWidget {
  const StaffManagePage({super.key, required this.api, required this.isAdmin});
  final ApiClient api;
  final bool isAdmin;

  @override
  State<StaffManagePage> createState() => _StaffManagePageState();
}

class _StaffManagePageState extends State<StaffManagePage> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final res = await widget.api.get('/api/admin/staff');
    return List<Map<String, dynamic>>.from(res['data'] as List);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _create() async {
    final emailCtl = TextEditingController();
    final passCtl = TextEditingController();
    String role = 'staff';
    String? error;
    final done = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: const Text('Provision staff account'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: emailCtl,
                    keyboardType: TextInputType.emailAddress,
                    decoration:
                        const InputDecoration(labelText: 'Email *')),
                const SizedBox(height: 8),
                TextField(
                    controller: passCtl,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'Password (min. 8 chars) *')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  items: const [
                    DropdownMenuItem(
                        value: 'staff', child: Text('Staff')),
                    DropdownMenuItem(
                        value: 'admin', child: Text('Admin')),
                  ],
                  onChanged: (v) => setDlg(() => role = v ?? 'staff'),
                  decoration:
                      const InputDecoration(labelText: 'Role'),
                ),
                if (error != null) ...[
                  const SizedBox(height: 8),
                  Text(error!,
                      style: const TextStyle(
                          fontSize: 12, color: AppTokens.red)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  await widget.api.post('/api/admin/staff', {
                    'email': emailCtl.text.trim(),
                    'password': passCtl.text,
                    'role': role,
                  });
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on ApiException catch (e) {
                  setDlg(() => error = e.message);
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (done == true && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isAdmin) return const _AdminOnly(what: 'staff accounts');
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(38, 24, 38, 30),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Panel(
              title: 'Staff & roles',
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              ),
            );
          }
          if (snap.hasError || !snap.hasData) {
            return Panel(
              title: 'Staff & roles',
              child: LoadError(
                message: 'Could not load staff accounts.',
                onRetry: _reload,
              ),
            );
          }
          final staff = snap.data!;
          return Panel(
            title: 'Staff & roles',
            subtitle: '${staff.length} provisioned account(s)',
            action: FlowButton(
              label: 'New staff',
              icon: Icons.add,
              onTap: _create,
            ),
            child: Column(
              children: [
                for (final s in staff)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 12),
                    decoration: const BoxDecoration(
                      border: Border(
                          bottom: BorderSide(color: AppTokens.border)),
                    ),
                    child: Row(
                      children: [
                        const CircleAvatar(
                          radius: 16,
                          backgroundColor: Color(0xFFEDEDF7),
                          child: Icon(Icons.person_outline,
                              size: 18, color: AppTokens.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text('${s['email']}',
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700)),
                              Text(
                                  'Created ${shortDate('${s['created_at'] ?? ''}')}',
                                  style: const TextStyle(
                                      fontSize: 10,
                                      color: AppTokens.muted)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: s['role'] == 'admin'
                                ? AppTokens.greenSoft
                                : AppTokens.primarySoft,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text('${s['role']}',
                              style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: s['role'] == 'admin'
                                      ? AppTokens.green
                                      : AppTokens.primaryDark)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------------- Audit logs (admin) ----------------

class AuditPage extends StatefulWidget {
  const AuditPage({super.key, required this.api, required this.isAdmin});
  final ApiClient api;
  final bool isAdmin;

  @override
  State<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends State<AuditPage> {
  String action = '';
  int page = 1;
  final actionCtl = TextEditingController();
  late Future<_AuditPage> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void dispose() {
    actionCtl.dispose();
    super.dispose();
  }

  Future<_AuditPage> _load() async {
    final query = <String, String>{'per_page': '15', 'page': '$page'};
    if (action.isNotEmpty) query['action'] = action;
    final res = await widget.api.get('/api/admin/audit-logs', query: query);
    final data = Map<String, dynamic>.from(res['data'] as Map);
    return _AuditPage(
      List<Map<String, dynamic>>.from(data['items'] as List),
      data['total'] as int,
      data['pages'] as int,
      data['page'] as int,
    );
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    if (!widget.isAdmin) return const _AdminOnly(what: 'audit logs');
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(38, 24, 38, 30),
      child: Column(
        children: [
          TextField(
            controller: actionCtl,
            decoration: const InputDecoration(
              hintText: 'Filter by action (e.g. request.processing)',
              prefixIcon: Icon(Icons.search),
            ),
            onSubmitted: (v) {
              action = v.trim();
              page = 1;
              _reload();
            },
          ),
          const SizedBox(height: 16),
          FutureBuilder<_AuditPage>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Panel(
                  title: 'Audit logs',
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                );
              }
              if (snap.hasError || !snap.hasData) {
                return Panel(
                  title: 'Audit logs',
                  child: LoadError(
                    message: 'Could not load audit logs.',
                    onRetry: _reload,
                  ),
                );
              }
              final data = snap.data!;
              return Panel(
                title: 'Audit logs',
                subtitle: '${data.total} entr${data.total == 1 ? 'y' : 'ies'}',
                child: Column(
                  children: [
                    if (data.items.isEmpty)
                      const EmptyState(
                          icon: Icons.history_outlined,
                          text: 'No audit entries yet.')
                    else
                      for (final l in data.items)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 12),
                          decoration: const BoxDecoration(
                            border: Border(
                                bottom:
                                    BorderSide(color: AppTokens.border)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: AppTokens.primarySoft,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(Icons.history,
                                    color: AppTokens.primary,
                                    size: 20),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text('${l['action']}',
                                        style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700)),
                                    Text(
                                        '${l['actor_email'] ?? 'system'} \u00b7 ${shortDate('${l['created_at'] ?? ''}')}'
                                        '${l['request_id'] != null ? ' \u00b7 request #${l['request_id']}' : ''}',
                                        style: const TextStyle(
                                            fontSize: 10,
                                            color: AppTokens.muted)),
                                    if ((l['details'] ?? '') != '')
                                      Text('${l['details']}',
                                          style: const TextStyle(
                                              fontSize: 10,
                                              color: AppTokens.muted)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: const BoxDecoration(
                        border: Border(
                            top: BorderSide(color: AppTokens.border)),
                      ),
                      child: Row(
                        mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                              'Page ${data.page} of ${data.pages}',
                              style: const TextStyle(
                                  fontSize: 10,
                                  color: AppTokens.muted)),
                          Row(
                            children: [
                              OutlinedButton(
                                onPressed: data.page > 1
                                    ? () {
                                        setState(
                                            () => page = data.page - 1);
                                        _reload();
                                      }
                                    : null,
                                child: const Text('<'),
                              ),
                              const SizedBox(width: 6),
                              OutlinedButton(
                                onPressed: data.page < data.pages
                                    ? () {
                                        setState(
                                            () => page = data.page + 1);
                                        _reload();
                                      }
                                    : null,
                                child: const Text('>'),
                              ),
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
}

class _AuditPage {
  _AuditPage(this.items, this.total, this.pages, this.page);
  final List<Map<String, dynamic>> items;
  final int total;
  final int pages;
  final int page;
}

// ---------------- Reports ----------------

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, required this.api});
  final ApiClient api;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  late Future<_Report> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_Report> _load() async {
    // MVP aggregates: first 100 requests. Phase 9 adds server-side reports.
    final res = await widget.api.get('/api/requests',
        query: {'per_page': '100', 'page': '1'});
    final data = Map<String, dynamic>.from(res['data'] as Map);
    final items = List<Map<String, dynamic>>.from(data['items'] as List);
    final byStatus = <String, int>{};
    final byType = <String, int>{};
    for (final r in items) {
      final s = '${r['status']}';
      byStatus[s] = (byStatus[s] ?? 0) + 1;
      final t = '${r['document_type'] ?? 'Other'}';
      byType[t] = (byType[t] ?? 0) + 1;
    }
    return _Report(byStatus, byType, data['total'] as int, items.length);
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(38, 24, 38, 30),
      child: FutureBuilder<_Report>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Panel(
              title: 'Monthly performance',
              child: Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator()),
              ),
            );
          }
          if (snap.hasError || !snap.hasData) {
            return Panel(
              title: 'Monthly performance',
              child: LoadError(
                message: 'Could not load reports.',
                onRetry: () => setState(() => _future = _load()),
              ),
            );
          }
          final r = snap.data!;
          final maxStatus = r.byStatus.values.fold<int>(
              1, (a, b) => a > b ? a : b);
          const order = [
            'Submitted',
            'Under Review',
            'Needs Correction',
            'Processing',
            'Ready for Pickup',
            'Completed',
            'Rejected',
            'Cancelled',
          ];
          return Column(
            children: [
              Panel(
                title: 'By status',
                subtitle:
                    'Based on the ${r.sampled} most recent of ${r.total} requests',
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                  child: Column(
                    children: [
                      for (final s in order)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 130,
                                child: ApiStatusChip(s),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius:
                                      BorderRadius.circular(5),
                                  child: LinearProgressIndicator(
                                    value: ((r.byStatus[s] ?? 0) /
                                            maxStatus)
                                        .clamp(0.0, 1.0),
                                    minHeight: 8,
                                    backgroundColor:
                                        const Color(0xFFEDF1F5),
                                    color: AppTokens.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              SizedBox(
                                width: 30,
                                child: Text('${r.byStatus[s] ?? 0}',
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Panel(
                title: 'By document type',
                subtitle: 'Same recent sample',
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                  child: Column(
                    children: [
                      for (final e in r.byType.entries)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Row(
                            mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                            children: [
                              Text(e.key,
                                  style: const TextStyle(
                                      fontSize: 11)),
                              Text('${e.value}',
                                  style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Report {
  _Report(this.byStatus, this.byType, this.total, this.sampled);
  final Map<String, int> byStatus;
  final Map<String, int> byType;
  final int total;
  final int sampled;
}

// ---------------- Settings ----------------

class StaffSettings extends StatelessWidget {
  const StaffSettings({super.key, required this.session});
  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(38, 24, 38, 30),
      child: Panel(
        title: 'Signed-in account',
        subtitle: 'Session managed by the API (JWT, 12h expiry)',
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${session.user?['email'] ?? ''}',
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700)),
              Text('Role: ${session.role}',
                  style: const TextStyle(
                      fontSize: 11, color: AppTokens.muted)),
              const SizedBox(height: 16),
              FlowButton(
                label: 'Sign out',
                icon: Icons.logout,
                secondary: true,
                onTap: () => session.signOut(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
