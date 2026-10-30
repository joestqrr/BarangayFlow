// Staff management screens on the live API: resident lookup, document-type
// catalog (admin edits), staff provisioning (admin), audit logs (admin),
// reports aggregates, and the staff account panel.
import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../api/fetch_cache.dart';
import '../../api/workflow.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_settings.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import 'staff_app.dart';
import 'staff_verifications.dart';
import 'staff_chrome.dart';

String shortDate(String iso) {
  final d = parseServerStamp(iso);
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
    final c = AppColors.of(context);
    return Center(
      child: Container(
        margin: const EdgeInsets.all(38),
        padding:
            const EdgeInsets.symmetric(vertical: 60, horizontal: 24),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: c.primarySoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(Icons.admin_panel_settings_outlined,
                  size: 32, color: c.primary),
            ),
            const SizedBox(height: 16),
            const Text('Admin only',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text('Only administrators can manage $what.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted)),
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
    final key = '/api/staff/residents?per_page=10&page=$page'
        '${search.isEmpty ? '' : '&search=$search'}';
    final res = await fetch(key, () => widget.api.get('/api/staff/residents', query: query));
    final data = Map<String, dynamic>.from(res['data'] as Map);
    return _ResidentPage(
      List<Map<String, dynamic>>.from(data['items'] as List),
      data['total'] as int,
      data['pages'] as int,
      data['page'] as int,
    );
  }

  void _reload() => setState(() {
        _future = _load();
      });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          staffGutter(context), 24, staffGutter(context), 30),
      child: Column(
        children: [
          FigmaSearchField(
            controller: searchCtl,
            minWidth: 0,
            hint: 'Search name, email, or contact number',
            onSubmitted: (v) {
              setState(() {
                search = v.trim();
                page = 1;
              });
              _reload();
            },
            // Backspacing to empty drops the applied query, so the list can
            // never sit empty behind an empty search box.
            onChanged: (v) {
              if (v.isNotEmpty || search.isEmpty) return;
              setState(() {
                search = '';
                page = 1;
              });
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
                      EmptyState(
                        icon: search.isEmpty
                            ? Icons.groups_outlined
                            : Icons.search_off_outlined,
                        // Two different situations, not one: a search that
                        // found nobody, or a barangay with no residents yet.
                        // The old copy said "match this search" even when no
                        // search was applied.
                        text: search.isEmpty
                            ? EmptyCopy.nothingYet
                            : EmptyCopy.noMatch,
                        // The way out of the search — backspacing the box used
                        // to be the only one.
                        action: search.isEmpty
                            ? null
                            : FigmaTextButton(
                                label: EmptyCopy.clearSearch,
                                onTap: () {
                                  searchCtl.clear();
                                  setState(() {
                                    search = '';
                                    page = 1;
                                  });
                                  _reload();
                                },
                              ),
                      )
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
    final c = AppColors.of(context);
    final name = '${r['full_name'] ?? 'Unnamed'}';
    return GestureDetector(
      onTap: () =>
          widget.onNavigate('resident-detail', residentId: r['id'] as int),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: c.border)),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: c.primarySoft,
              child: Text(
                  name.split(' ').where((p) => p.isNotEmpty).map((p) => p[0]).take(2).join().toUpperCase(),
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: c.primaryDark)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: const TextStyle(
                          fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                  Text('${r['email'] ?? ''}',
                      style: TextStyle(
                          fontSize: AppTokens.fsSmall, color: c.muted)),
                ],
              ),
            ),
            Text('${r['contact_number'] ?? ''}',
                style:
                    TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, color: c.muted),
          ],
        ),
      ),
    );
  }

  Widget _pager(_ResidentPage data) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text('Page ${data.page} of ${data.pages} \u00b7 ${data.total} total',
              style:
                  TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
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
    final res = await fetch(
      '/api/staff/residents/${widget.residentId}',
      () => widget.api.get('/api/staff/residents/${widget.residentId}'),
    );
    return Map<String, dynamic>.from(res['data'] as Map);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const DelayedLoading(child: Center(child: CircularProgressIndicator()));
        }
        if (snap.hasError || !snap.hasData) {
          return SingleChildScrollView(
            padding: const EdgeInsets.all(38),
            child: LoadError(
              message: 'Could not load this resident.',
              onRetry: () => setState(() {
                _future = _load();
              }),
            ),
          );
        }
        final r = snap.data!;
        final reqs =
            List<Map<String, dynamic>>.from(r['requests'] as List? ?? []);
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
              staffGutter(context), 20, staffGutter(context), 30),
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
                    ? Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(EmptyCopy.nothingYet,
                            style: TextStyle(
                                fontSize: AppTokens.fsSmall, color: c.muted)),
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
                                decoration: BoxDecoration(
                                  border: Border(
                                      bottom: BorderSide(
                                          color: c.border)),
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
                                              style: TextStyle(
                                                  fontSize: AppTokens.fsSmall,
                                                  fontWeight:
                                                      FontWeight.w700,
                                                  color: c.primaryDark)),
                                          Text(
                                              '${q['document_type'] ?? '-'} \u00b7 ${shortDate('${q['updated_at'] ?? ''}')}',
                                              style: TextStyle(
                                                  fontSize: AppTokens.fsSmall,
                                                  color: c.muted)),
                                        ],
                                      ),
                                    ),
                                    ApiStatusChip('${q['status']}',
                                        label: statusLabelOf(q)),
                                    const SizedBox(width: 8),
                                    Icon(Icons.chevron_right,
                                        color: c.muted),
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

  Widget _kv(String small, String strong) {
    final c = AppColors.of(context);
    return SizedBox(
        width: 220,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(small,
                style:
                    TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
            const SizedBox(height: 4),
            Text(strong,
                style: const TextStyle(
                    fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w600)),
          ],
        ),
      );
  }
}

// ---------------- Staff management (admin) ----------------

class StaffManagePage extends StatefulWidget {
  const StaffManagePage(
      {super.key,
      required this.api,
      required this.isAdmin,
      this.currentUserId});
  final ApiClient api;
  final bool isAdmin;

  /// Signed-in admin's user id — drives the "You" row so an admin can never
  /// deactivate or demote their own account from this list.
  final int? currentUserId;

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
    final res = await fetch('/api/admin/staff', () => widget.api.get('/api/admin/staff'));
    return List<Map<String, dynamic>>.from(res['data'] as List);
  }

  void _reload() => setState(() {
        _future = _load();
      });

  Future<void> _update(int id, Map<String, dynamic> patch) async {
    try {
      final res = await widget.api.patch('/api/admin/staff/$id', patch);
      // Role/active flags changed, so the staff list is stale.
      invalidateApiCache('/api/admin/staff');
      if (mounted) {
        _reload();
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${res['message'] ?? 'Updated.'}')));
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _confirmDeactivate(Map<String, dynamic> s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Deactivate account?'),
        content: Text(
            '${s['email']} will no longer be able to sign in. You cannot deactivate yourself.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Deactivate')),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _update(s['id'] as int, {'is_active': false});
    }
  }

  Future<void> _create() async {
    final c = AppColors.of(context);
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
                    decoration: InputDecoration(
                        labelText: 'Email *',
                        errorText:
                            error == 'Email is required.' ? error : null)),
                const SizedBox(height: 8),
                TextField(
                    controller: passCtl,
                    obscureText: true,
                    decoration: InputDecoration(
                        labelText: 'Password (min. 8 chars) *',
                        errorText: error != null &&
                                error!.startsWith('Password must')
                            ? error
                            : null)),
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
                      style: TextStyle(
                          fontSize: AppTokens.fsSmall, color: c.red)),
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
                final email = emailCtl.text.trim();
                final pass = passCtl.text;
                if (email.isEmpty) {
                  setDlg(() => error = 'Email is required.');
                  return;
                }
                if (pass.length < 8) {
                  setDlg(() =>
                      error = 'Password must be at least 8 characters.');
                  return;
                }
                try {
                  await widget.api.post('/api/admin/staff', {
                    'email': email,
                    'password': pass,
                    'role': role,
                  });
                  invalidateApiCache('/api/admin/staff');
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
    final c = AppColors.of(context);
    if (!widget.isAdmin) return const _AdminOnly(what: 'staff accounts');
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          staffGutter(context), 24, staffGutter(context), 30),
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Panel(
              title: 'Staff & roles',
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
                    decoration: BoxDecoration(
                      border: Border(
                          bottom: BorderSide(color: c.border)),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: c.primarySoft,
                          child: Icon(Icons.person_outline,
                              size: 18, color: c.primary),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              Text('${s['email']}',
                                  style: const TextStyle(
                                      fontSize: AppTokens.fsSmall,
                                      fontWeight: FontWeight.w700)),
                              Text(
                                  'Created ${shortDate('${s['created_at'] ?? ''}')}',
                                  style: TextStyle(
                                      fontSize: AppTokens.fsSmall,
                                      color: c.muted)),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: s['is_active'] == false
                                ? c.fieldBg
                                : s['role'] == 'admin'
                                    ? c.greenSoft
                                    : c.primarySoft,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                              '${s['is_active'] == false ? 'inactive' : s['role']}',
                              style: TextStyle(
                                  fontSize: AppTokens.fsSmall,
                                  fontWeight: FontWeight.w700,
                                  color: s['is_active'] == false
                                      ? c.muted
                                      : s['role'] == 'admin'
                                          ? c.green
                                          : c.primaryDark)),
                        ),
                        if (s['id'] == widget.currentUserId)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: c.primarySoft,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text('You',
                                style: TextStyle(
                                    fontSize: AppTokens.fsSmall,
                                    fontWeight: FontWeight.w700,
                                    color: c.primaryDark)),
                          )
                        else
                          PopupMenuButton<String>(
                            tooltip: 'Manage account',
                            onSelected: (action) {
                              final id = s['id'] as int;
                              if (action == 'toggle-role') {
                                _update(id, {
                                  'role': s['role'] == 'admin'
                                      ? 'staff'
                                      : 'admin'
                                });
                              } else if (action == 'deactivate') {
                                _confirmDeactivate(s);
                              } else if (action == 'activate') {
                                _update(id, {'is_active': true});
                              }
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'toggle-role',
                                child: Text(s['role'] == 'admin'
                                    ? 'Make staff'
                                    : 'Make admin'),
                              ),
                              if (s['is_active'] == false)
                                const PopupMenuItem(
                                  value: 'activate',
                                  child: Text('Activate'),
                                )
                              else
                                const PopupMenuItem(
                                  value: 'deactivate',
                                  child: Text('Deactivate'),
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
    );
  }
}

// ---------------- Audit logs (admin) ----------------

/// Human wording for an audit action. The stored action stays the machine
/// key (`workflow.published`) so filters keep working; only the row label is
/// friendly, and the detail line carries the compact diff the server wrote.
String auditActionLabel(String action) {
  switch (action) {
    case 'workflow.published':
      return 'Workflow published';
    case 'staff.create':
      return 'Staff account created';
    case 'staff.update':
      return 'Staff account updated';
    case 'catalog.published':
      return 'Document type published';
  }
  if (action.startsWith('request.')) {
    final status = action.substring('request.'.length).replaceAll('_', ' ');
    return status.isEmpty
        ? 'Request updated'
        : 'Request ${status[0].toUpperCase()}${status.substring(1)}';
  }
  return action;
}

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
    final key = '/api/admin/audit-logs?per_page=15&page=$page'
        '${action.isEmpty ? '' : '&action=$action'}';
    final res = await fetch(key, () => widget.api.get('/api/admin/audit-logs', query: query));
    final data = Map<String, dynamic>.from(res['data'] as Map);
    return _AuditPage(
      List<Map<String, dynamic>>.from(data['items'] as List),
      data['total'] as int,
      data['pages'] as int,
      data['page'] as int,
    );
  }

  void _reload() => setState(() {
        _future = _load();
      });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    if (!widget.isAdmin) return const _AdminOnly(what: 'audit logs');
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          staffGutter(context), 24, staffGutter(context), 30),
      child: Column(
        children: [
          FigmaSearchField(
            controller: actionCtl,
            minWidth: 0,
            hint: 'Filter by action (e.g. request.processing)',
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
                          text: EmptyCopy.nothingYet)
                    else
                      for (final l in data.items)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 12),
                          decoration: BoxDecoration(
                            border: Border(
                                bottom:
                                    BorderSide(color: c.border)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: c.primarySoft,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(Icons.history,
                                    color: c.primary,
                                    size: 20),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(auditActionLabel('${l['action']}'),
                                        style: const TextStyle(
                                            fontSize: AppTokens.fsSmall,
                                            fontWeight: FontWeight.w700)),
                                    Text(
                                        '${l['actor_email'] ?? 'system'} \u00b7 ${shortDate('${l['created_at'] ?? ''}')}'
                                        '${l['request_id'] != null ? ' \u00b7 request #${l['request_id']}' : ''}',
                                        style: TextStyle(
                                            fontSize: AppTokens.fsSmall,
                                            color: c.muted)),
                                    if ((l['details'] ?? '') != '')
                                      Text('${l['details']}',
                                          style: TextStyle(
                                              fontSize: AppTokens.fsSmall,
                                              color: c.muted)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        border: Border(
                            top: BorderSide(color: c.border)),
                      ),
                      child: Row(
                        mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                              'Page ${data.page} of ${data.pages}',
                              style: TextStyle(
                                  fontSize: AppTokens.fsSmall,
                                  color: c.muted)),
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

// ---------------- Reports (server-side, Phase 9) ----------------

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key, required this.api});
  final ApiClient api;

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  int days = 30;
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final res = await fetch(
      '/api/reports/summary?days=$days',
      () => widget.api.get('/api/reports/summary', query: {'days': '$days'}),
    );
    return Map<String, dynamic>.from(res['data'] as Map);
  }

  void _reload() => setState(() {
        _future = _load();
      });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          staffGutter(context), 24, staffGutter(context), 30),
      child: Column(
        children: [
          Row(
            children: [
              Text('Period:',
                  style: TextStyle(
                      fontSize: AppTokens.fsSmall,
                      fontWeight: FontWeight.w700,
                      color: c.muted)),
              const SizedBox(width: 10),
              for (final d in [7, 30, 90])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text('$d days'),
                    selected: days == d,
                    onSelected: (_) {
                      setState(() => days = d);
                      _reload();
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          FutureBuilder<Map<String, dynamic>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Panel(
                  title: 'Service performance',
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
                  title: 'Service performance',
                  child: LoadError(
                    message: 'Could not load reports.',
                    onRetry: _reload,
                  ),
                );
              }
              return _content(snap.data!);
            },
          ),
        ],
      ),
    );
  }

  Widget _content(Map<String, dynamic> r) {
    final c = AppColors.of(context);
    final byStatus =
        Map<String, dynamic>.from(r['by_status'] as Map? ?? {});
    final byType = Map<String, dynamic>.from(r['by_type'] as Map? ?? {});
    final perDay = List<Map<String, dynamic>>.from(r['per_day'] as List? ?? []);
    final avg = r['avg_processing_hours'];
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
    final maxStatus = order
        .map((s) => (byStatus[s] ?? 0) as int)
        .fold<int>(1, (a, b) => a > b ? a : b);
    final maxDay = perDay
        .map((d) => (d['received'] ?? 0) as int)
        .fold<int>(1, (a, b) => a > b ? a : b);
    Widget stat(String label, String value) => Expanded(
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w800)),
                Text(label,
                    style: TextStyle(
                        fontSize: AppTokens.fsSmall, color: c.muted)),
              ],
            ),
          ),
        );
    return Column(
      children: [
        Row(
          children: [
            stat('Received', '${r['received_total']}'),
            const SizedBox(width: 12),
            stat('Outstanding now', '${r['outstanding_now']}'),
            const SizedBox(width: 12),
            stat('Completed', '${r['completed']}'),
            const SizedBox(width: 12),
            stat('Rejected', '${r['rejected']}'),
          ],
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'Average processing time',
          subtitle:
              'Submitted \u2192 Completed${r['completed_sample'] == 0 ? '' : ' (${r['completed_sample']} completion${r['completed_sample'] == 1 ? '' : 's'} in period)'}',
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Text(
                avg == null
                    ? 'No completions in this period yet.'
                    : '$avg hours',
                style: const TextStyle(
                    fontSize: 22, fontWeight: FontWeight.w800)),
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'By status',
          subtitle: '${r['from']} \u2192 ${r['to']}',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
            child: Column(
              children: [
                for (final s in order)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(
                      children: [
                        // Wide enough for the longest label ("Needs
                        // Correction"); a narrower box ellipsises it.
                        SizedBox(
                          width: 158,
                          child: ApiStatusChip(s),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: LinearProgressIndicator(
                              value: (((byStatus[s] ?? 0) as int) /
                                      maxStatus)
                                  .clamp(0.0, 1.0),
                              minHeight: 8,
                              backgroundColor:
                                  c.progressBg,
                              color: c.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 30,
                          child: Text('${byStatus[s] ?? 0}',
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                  fontSize: AppTokens.fsSmall,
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
          subtitle: 'Received in period',
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
            child: Column(
              children: [
                if (byType.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('No requests in this period.',
                        style: TextStyle(
                            fontSize: AppTokens.fsSmall, color: c.muted)),
                  )
                else
                  for (final e in byType.entries)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Row(
                        mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                        children: [
                          Text(e.key,
                              style:
                                  const TextStyle(fontSize: AppTokens.fsSmall)),
                          Text('${e.value}',
                              style: const TextStyle(
                                  fontSize: AppTokens.fsSmall,
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          title: 'Received per day',
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: SizedBox(
              height: 90,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final d in perDay)
                      Tooltip(
                        message:
                            '${d['date']}: ${d['received']}',
                        child: Container(
                          width: 8,
                          height: ((((d['received'] ?? 0) as int) /
                                          maxDay) *
                                      70)
                                  .clamp(4.0, 70.0),
                          margin:
                              const EdgeInsets.only(right: 3),
                          decoration: BoxDecoration(
                            color: c.primary,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------- Settings ----------------

/// Workflow configuration (Phase C, plan section 10).
///
/// The server owns every rule: this form renders the canonical pair list it
/// receives, submits one `workflow_config` object, and maps a 422's
/// field-level `errors` back onto the offending row. Staff without
/// `settings.edit` see the same section read-only — the API would refuse the
/// save anyway.
class WorkflowSettingsSection extends StatefulWidget {
  const WorkflowSettingsSection({super.key, required this.session, this.api});

  final AuthSession session;

  /// Injectable for tests; defaults to the signed-in session's client.
  final ApiClient? api;

  @override
  State<WorkflowSettingsSection> createState() => _WorkflowSettingsSectionState();
}

class _WorkflowSettingsSectionState extends State<WorkflowSettingsSection> {
  ApiClient get _api => widget.api ?? widget.session.authed();
  bool get _canEdit => widget.session.can('settings.edit');

  bool _loading = true;
  String? _loadError;
  Map<String, TextEditingController> _labels = {};
  bool _cancellation = true;
  Set<String> _disabled = {};
  Map<String, bool> _remarks = {};
  List<({String from, String to})> _pairs = [];
  Map<String, String> _errors = {};
  List<String> _warnings = [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final ctl in _labels.values) {
      ctl.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final res = await _api.get('/api/admin/barangay');
      _apply(Map<String, dynamic>.from(res['data'] as Map));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = e is ApiException ? e.message : 'Could not load the workflow.';
      });
    }
  }

  void _apply(Map<String, dynamic> data) {
    final wf = Map<String, dynamic>.from((data['workflow'] as Map?) ?? {});
    for (final ctl in _labels.values) {
      ctl.dispose();
    }
    final config = WorkflowConfig.fromJson(wf);
    final pairs = <({String from, String to})>[];
    for (final raw in (wf['pairs'] as List? ?? const [])) {
      if (raw is Map) pairs.add((from: '${raw['from']}', to: '${raw['to']}'));
    }
    setState(() {
      _labels = {
        for (final s in canonicalStatuses)
          s: TextEditingController(text: config.label(s)),
      };
      _cancellation = config.cancellationEnabled;
      _disabled = {
        for (final pair in config.disabledPairs) '${pair[0]}|${pair[1]}',
      };
      _remarks = {
        for (final s in canonicalStatuses) s: config.requiresRemarks(s),
      };
      _pairs = pairs;
      _warnings = [
        for (final w in (data['warnings'] as List? ?? const [])) '$w',
      ];
      _errors = {};
      _loading = false;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _errors = {};
    });
    final payload = <String, dynamic>{
      'workflow_config': {
        'status_labels': {
          for (final s in canonicalStatuses) s: _labels[s]!.text.trim(),
        },
        'cancellation_enabled': _cancellation,
        'disabled_transitions': [
          for (final entry in _disabled)
            if (entry.split('|').length == 2) entry.split('|'),
        ],
        'required_remarks': {
          for (final s in canonicalStatuses)
            if (s != 'Submitted') s: _remarks[s] ?? false,
        },
      },
    };
    try {
      final res = await _api.patch('/api/admin/barangay', payload);
      if (!mounted) return;
      _apply(Map<String, dynamic>.from(res['data'] as Map));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Workflow saved.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        // Field errors land on their row; the message covers the rest.
        _errors = e.errors;
        if (e.errors.isEmpty) _warnings = [e.message];
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _warnings = ['Could not save the workflow. Try again.']);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _pairKey(String from, String to) => '$from|$to';

  /// A plain switch row. `SwitchListTile` cannot be used inside `Panel`: the
  /// tile paints its background on the nearest Material, and Panel's own
  /// decorated box hides it (the framework asserts on exactly that).
  Widget _switchRow({
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool>? onChanged,
    Key? key,
    Color? subtitleColor,
  }) {
    final c = AppColors.of(context);
    return Padding(
      key: key,
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: AppTokens.fsSmall,
                        fontWeight: FontWeight.w700,
                        color: c.ink)),
                if (subtitle != null && subtitle.isNotEmpty)
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: AppTokens.fsMeta,
                          color: subtitleColor ?? c.muted)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }

  bool _enabled(String from, String to) => !_disabled.contains(_pairKey(from, to));

  void _togglePair(String from, String to, bool enabled) {
    setState(() {
      final key = _pairKey(from, to);
      if (enabled) {
        _disabled.remove(key);
      } else {
        _disabled.add(key);
      }
      _errors.remove('disabled_transitions');
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    if (_loading) {
      return const Panel(
        title: 'Workflow',
        child: DelayedLoading(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 30),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
      );
    }
    if (_loadError != null) {
      return Panel(
        title: 'Workflow',
        child: LoadError(message: _loadError!, onRetry: _load),
      );
    }

    final banner = <String>[
      ..._warnings,
      if (_errors['workflow_config'] != null) _errors['workflow_config']!,
      if (_errors['status_labels'] != null) _errors['status_labels']!,
    ];

    return Panel(
      title: 'Workflow',
      subtitle: _canEdit
          ? 'Labels, cancellation, transitions and remarks for this barangay'
          : 'Read-only — your account cannot change settings',
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (banner.isNotEmpty) ...[
              for (final message in banner)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.orangeSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 18, color: c.orange),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(message,
                            style: TextStyle(
                                fontSize: AppTokens.fsSmall, color: c.ink)),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 6),
            ],
            Text('Status labels',
                style: TextStyle(
                    fontSize: AppTokens.fsSmall,
                    fontWeight: FontWeight.w700,
                    color: c.ink)),
            Text('The key stays the same; only what staff and residents read changes.',
                style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final status in canonicalStatuses)
                  SizedBox(
                    width: 260,
                    child: TextField(
                      key: ValueKey('label-$status'),
                      controller: _labels[status],
                      enabled: _canEdit,
                      maxLength: 40,
                      // The transition grid prints these labels, so keep it in
                      // step with what is being typed.
                      onChanged: _canEdit ? (_) => setState(() {}) : null,
                      decoration: InputDecoration(
                        labelText: status,
                        counterText: '',
                        errorText: _errors['status_labels.$status'],
                        isDense: true,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _switchRow(
              key: const ValueKey('workflow-cancellation'),
              title: 'Residents and staff can cancel',
              subtitle: _errors['cancellation_enabled'] ??
                  'Off means no request can be withdrawn in this barangay.',
              subtitleColor:
                  _errors['cancellation_enabled'] != null ? c.red : null,
              value: _cancellation,
              onChanged: _canEdit
                  ? (v) => setState(() {
                        _cancellation = v;
                        _errors.remove('cancellation_enabled');
                      })
                  : null,
            ),
            const SizedBox(height: 10),
            Text('Allowed transitions',
                style: TextStyle(
                    fontSize: AppTokens.fsSmall,
                    fontWeight: FontWeight.w700,
                    color: c.ink)),
            Text('Untick a step to disable it. A status may never lose its last exit.',
                style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final pair in _pairs)
                  FilterChip(
                    key: ValueKey('transition-${pair.from}-${pair.to}'),
                    label: Text(
                        '${_labels[pair.from]?.text.trim().isNotEmpty == true ? _labels[pair.from]!.text.trim() : pair.from}'
                        ' \u2192 '
                        '${_labels[pair.to]?.text.trim().isNotEmpty == true ? _labels[pair.to]!.text.trim() : pair.to}'),
                    selected: _enabled(pair.from, pair.to),
                    onSelected:
                        _canEdit ? (v) => _togglePair(pair.from, pair.to, v) : null,
                  ),
              ],
            ),
            if (_errors['disabled_transitions'] != null) ...[
              const SizedBox(height: 8),
              Text(_errors['disabled_transitions']!,
                  style: TextStyle(fontSize: AppTokens.fsSmall, color: c.red)),
            ],
            const SizedBox(height: 14),
            Text('Remarks required',
                style: TextStyle(
                    fontSize: AppTokens.fsSmall,
                    fontWeight: FontWeight.w700,
                    color: c.ink)),
            Text('Corrections and rejections always need a reason.',
                style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
            for (final status in canonicalStatuses)
              if (status != 'Submitted')
                _switchRow(
                  key: ValueKey('remarks-$status'),
                  title: _labels[status]?.text.trim().isNotEmpty == true
                      ? _labels[status]!.text.trim()
                      : status,
                  // The floor is server-enforced; show it as locked, not as a
                  // toggle that would silently snap back.
                  subtitle: (status == 'Needs Correction' ||
                          status == 'Rejected')
                      ? 'Always required'
                      : _errors['required_remarks.$status'],
                  subtitleColor: _errors['required_remarks.$status'] != null
                      ? c.red
                      : null,
                  value: status == 'Needs Correction' ||
                      status == 'Rejected' ||
                      (_remarks[status] ?? false),
                  onChanged: (_canEdit &&
                          status != 'Needs Correction' &&
                          status != 'Rejected')
                      ? (v) => setState(() {
                            _remarks[status] = v;
                            _errors.remove('required_remarks.$status');
                          })
                      : null,
                ),
            const SizedBox(height: 10),
            if (_canEdit)
              _saving
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5)),
                    )
                  : FlowButton(
                      key: const ValueKey('workflow-save'),
                      label: 'Save workflow',
                      icon: Icons.save_outlined,
                      onTap: _save,
                    ),
          ],
        ),
      ),
    );
  }
}

class StaffSettings extends StatefulWidget {
  const StaffSettings({super.key, required this.session, this.onNavigate});
  final AuthSession session;

  /// The staff shell's router. Absent in tests; used only for the review queue
  /// shortcut, which is a different page rather than another settings card.
  final ValueChanged<String>? onNavigate;

  @override
  State<StaffSettings> createState() => _StaffSettingsState();
}

class _StaffSettingsState extends State<StaffSettings> {
  Future<Map<String, dynamic>>? _settings;

  @override
  void initState() {
    super.initState();
    if (widget.session.role == 'admin') {
      _settings = widget.session
          .authed()
          .get('/api/admin/settings')
          .then((res) => Map<String, dynamic>.from(res['data'] as Map));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final session = widget.session;
    final settings = AppSettingsScope.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
          staffGutter(context), 24, staffGutter(context), 30),
      child: Column(
        children: [
          // The same two controls the resident Settings page offers. A staff
          // member works at a desk all day; without this the only way into
          // dark mode would be the operating system.
          Panel(
            title: 'Display',
            subtitle: 'Applies instantly and is remembered on this device',
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Text size',
                            style: TextStyle(
                                fontSize: AppTokens.fsSmall,
                                fontWeight: FontWeight.w700,
                                color: c.ink)),
                      ),
                      Text(settings.textScaleLabel,
                          style: TextStyle(
                              fontSize: AppTokens.fsMeta,
                              fontWeight: FontWeight.w600,
                              color: c.muted)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  // Capped, not stretched: a 900px-wide pill row reads as a
                  // toolbar, not a 4-way choice.
                  SizedBox(
                    width: 380,
                    child: SegmentedControl(
                      labels: AppSettings.textScaleLabels,
                      selected: settings.textScaleIndex,
                      semanticsPrefix: 'text size',
                      onSelect: settings.setTextScaleIndex,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Appearance',
                            style: TextStyle(
                                fontSize: AppTokens.fsSmall,
                                fontWeight: FontWeight.w700,
                                color: c.ink)),
                      ),
                      Text(['System', 'Light', 'Dark'][settings.themeMode.index],
                          style: TextStyle(
                              fontSize: AppTokens.fsMeta,
                              fontWeight: FontWeight.w600,
                              color: c.muted)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: 380,
                    child: SegmentedControl(
                      labels: const ['System', 'Light', 'Dark'],
                      selected: settings.themeMode.index,
                      semanticsPrefix: 'appearance',
                      // Origin-aware, same as resident Settings: the wipe
                      // starts at the pill that was clicked.
                      onSelectAt: (i, origin) => settings
                          .setThemeMode(ThemeMode.values[i], origin: origin),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Panel(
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
                      style: TextStyle(
                          fontSize: AppTokens.fsSmall, color: c.muted)),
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
          if (_settings != null) ...[
            const SizedBox(height: 16),
            Panel(
              title: 'Effective server settings',
              subtitle: 'Admin readout — secrets are never exposed here',
              child: FutureBuilder<Map<String, dynamic>>(
                future: _settings,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const DelayedLoading(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    );
                  }
                  if (snap.hasError || !snap.hasData) {
                    return Padding(
                      padding: EdgeInsets.all(20),
                      child: Text('Could not load settings.',
                          style: TextStyle(
                              fontSize: AppTokens.fsSmall, color: c.muted)),
                    );
                  }
                  final s = snap.data!;
                  Widget row(String k, String v) => Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 10),
                        child: Row(
                          mainAxisAlignment:
                              MainAxisAlignment.spaceBetween,
                          children: [
                            Text(k,
                                style: TextStyle(
                                    fontSize: AppTokens.fsSmall,
                                    color: c.muted)),
                            Text(v,
                                style: const TextStyle(
                                    fontSize: AppTokens.fsSmall,
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),
                      );
                  return Column(
                    children: [
                      row('Upload cap', '${s['max_upload_mb']} MB'),
                      row('Session expiry',
                          '${s['jwt_expires_hours']} hours'),
                      row('Auth rate limit',
                          '${s['rate_limit_auth_per_minute']}/min'),
                      row('CORS origins', '${s['cors_origins']}'),
                      row('Environment', '${s['flask_env']}'),
                    ],
                  );
                },
              ),
            ),
          ],
          const SizedBox(height: 16),
          // Phase C: the lifecycle this barangay runs. Read-only without
          // settings.edit; the API refuses the save either way.
          WorkflowSettingsSection(session: session),
          const SizedBox(height: 16),
          // Phase D: the identity policy (settings.edit) and the queue
          // shortcut (verifications.review) are separate permissions, so a
          // reviewer without settings.edit still gets the button.
          VerificationPolicySection(
            session: session,
            onReviewQueue: session.can('verifications.review') &&
                    widget.onNavigate != null
                ? () => widget.onNavigate!('verifications')
                : null,
          ),
        ],
      ),
    );
  }
}
