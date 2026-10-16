// My Requests + Detail + Notifications + Profile, backed by the live API.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../api/file_download.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/phone_shell.dart';
import 'resident_app.dart';

class RequestListScreen extends StatefulWidget {
  const RequestListScreen(
      {super.key, required this.api, required this.onNavigate});
  final ApiClient api;
  final ResidentNav onNavigate;

  @override
  State<RequestListScreen> createState() => _RequestListScreenState();
}

class _RequestListScreenState extends State<RequestListScreen> {
  String filter = 'All';
  String search = '';
  final searchCtl = TextEditingController();
  late Future<_Page> _future;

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

  Future<_Page> _load() async {
    final query = <String, String>{'per_page': '20', 'page': '1'};
    if (filter != 'All') query['status'] = filter;
    if (search.isNotEmpty) query['search'] = search;
    final res = await widget.api.get('/api/requests', query: query);
    final data = Map<String, dynamic>.from(res['data'] as Map);
    return _Page(List<Map<String, dynamic>>.from(data['items'] as List),
        data['total'] as int);
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MobileHeader(
            title: 'My Requests',
            onNotifications: () => widget.onNavigate('notifications')),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                TextField(
                  controller: searchCtl,
                  decoration: const InputDecoration(
                    hintText: 'Search reference number',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onSubmitted: (v) {
                    search = v.trim();
                    _reload();
                  },
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in [
                        'All',
                        'Submitted',
                        'Under Review',
                        'Processing',
                        'Ready for Pickup'
                      ])
                        GestureDetector(
                          onTap: () {
                            setState(() => filter = f);
                            _reload();
                          },
                          child: Container(
                            margin: const EdgeInsets.only(right: 7),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 13, vertical: 8),
                            decoration: BoxDecoration(
                              color: filter == f
                                  ? AppTokens.primarySoft
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: filter == f
                                    ? const Color(0xFFA7C7ED)
                                    : AppTokens.border,
                              ),
                            ),
                            child: Text(f,
                                style: TextStyle(
                                    fontSize: 10,
                                    color: filter == f
                                        ? AppTokens.primary
                                        : AppTokens.muted,
                                    fontWeight: filter == f
                                        ? FontWeight.w700
                                        : FontWeight.w400)),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                FutureBuilder<_Page>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 40),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    if (snap.hasError) {
                      return LoadError(
                        message: 'Could not load requests.',
                        onRetry: _reload,
                      );
                    }
                    final items = snap.data!.items;
                    if (items.isEmpty) {
                      return const EmptyState(
                        icon: Icons.description_outlined,
                        text: 'No requests yet. Start one from Home.',
                      );
                    }
                    return Column(
                      children: [
                        for (final r in items) _card(r),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _card(Map<String, dynamic> r) {
    return GestureDetector(
      onTap: () =>
          widget.onNavigate('detail', requestId: r['id'] as int),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppTokens.primaryDark.withValues(alpha: 0.07),
              blurRadius: 26,
              offset: const Offset(0, 9),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppTokens.primarySoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.description_outlined,
                      color: AppTokens.primary, size: 20),
                ),
                ApiStatusChip('${r['status']}'),
              ],
            ),
            const SizedBox(height: 10),
            Text('${r['document_type']}',
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700)),
            Text('${r['reference_number']}',
                style:
                    const TextStyle(fontSize: 10, color: AppTokens.muted)),
            const SizedBox(height: 11),
            Container(
              padding: const EdgeInsets.only(top: 9),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFFEDF0F3))),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Tap to view timeline',
                      style:
                          TextStyle(fontSize: 10, color: AppTokens.muted)),
                  Icon(Icons.chevron_right,
                      size: 18, color: AppTokens.muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Page {
  _Page(this.items, this.total);
  final List<Map<String, dynamic>> items;
  final int total;
}

class RequestDetailScreen extends StatefulWidget {
  const RequestDetailScreen({
    super.key,
    required this.api,
    required this.requestId,
    required this.onNavigate,
  });
  final ApiClient api;
  final int requestId;
  final ResidentNav onNavigate;

  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  late Future<_Detail> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_Detail> _load() async {
    final detail = await widget.api.get('/api/requests/${widget.requestId}');
    final history =
        await widget.api.get('/api/requests/${widget.requestId}/history');
    return _Detail(
      Map<String, dynamic>.from(detail['data'] as Map),
      List<Map<String, dynamic>>.from(history['data'] as List),
    );
  }

  Future<void> _cancel() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel request?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Keep it')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Cancel request',
                  style: TextStyle(color: AppTokens.red))),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    try {
      await widget.api.post('/api/requests/${widget.requestId}/cancel', {});
      if (mounted) setState(() => _future = _load());
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  Future<void> _resubmit(String purpose) async {
    try {
      await widget.api.post(
          '/api/requests/${widget.requestId}/resubmit', {'purpose': purpose});
      if (mounted) setState(() => _future = _load());
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
  }

  /// Statuses the API accepts resident uploads in (mirror of
  /// RESIDENT_ATTACHABLE in backend/services/requests.py — enforced there).
  static const _uploadable = {'Submitted', 'Under Review', 'Needs Correction'};
  bool _uploading = false;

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

  Future<void> _addFile() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
      withData: kIsWeb,
    );
    if (picked == null || picked.files.isEmpty || !mounted) return;
    final file = picked.files.single;
    // Client pre-check only; the server limit (MAX_UPLOAD_MB) is authoritative.
    if (file.size > 5 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('File exceeds the 5 MB limit.')));
      return;
    }
    setState(() => _uploading = true);
    try {
      if (file.bytes != null) {
        await widget.api.uploadBytes(
          '/api/requests/${widget.requestId}/attachments',
          file.bytes!,
          file.name,
          'file',
        );
      } else if (file.path != null) {
        await widget.api.upload(
          '/api/requests/${widget.requestId}/attachments',
          file.path!,
          'file',
        );
      }
      if (mounted) {
        setState(() => _future = _load());
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('File uploaded.')));
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MobileHeader(
            title: 'Request details',
            back: true,
            onBack: () => widget.onNavigate('requests')),
        Expanded(
          child: FutureBuilder<_Detail>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError || !snap.hasData) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: LoadError(
                    message: 'Could not load this request.',
                    onRetry: () => setState(() => _future = _load()),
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
    final req = d.detail;
    final history = d.history;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Eyebrow('Reference number'),
                          Text('${req['reference_number']}',
                              style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                    ApiStatusChip('${req['status']}'),
                  ],
                ),
                const Divider(height: 28),
                const Text('Document',
                    style:
                        TextStyle(fontSize: 10, color: AppTokens.muted)),
                Text('${req['document_type']}',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 5),
                const Text('Purpose',
                    style:
                        TextStyle(fontSize: 10, color: AppTokens.muted)),
                Text('${req['purpose']}',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700)),
                if ((req['staff_remarks'] ?? '') != '') ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTokens.primarySoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Staff remarks',
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: AppTokens.primaryDark)),
                        Text('${req['staff_remarks']}',
                            style: const TextStyle(
                                fontSize: 12,
                                color: AppTokens.primaryDark)),
                      ],
                    ),
                  ),
                ],
                if ((req['pickup_instructions'] ?? '') != '') ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTokens.greenSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Pickup instructions',
                            style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: AppTokens.green)),
                        Text('${req['pickup_instructions']}',
                            style: const TextStyle(
                                fontSize: 12, color: AppTokens.green)),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Request timeline',
                    style:
                        TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                const SizedBox(height: 12),
                for (int i = 0; i < history.length; i++)
                  _step(history[i], i == history.length - 1,
                      i < history.length - 1),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _attachments(req),
          const SizedBox(height: 12),
          if (req['status'] == 'Needs Correction')
            FlowButton(
              label: 'Resubmit for review',
              full: true,
              onTap: () => _resubmit('${req['purpose']}'),
            ),
          if (req['status'] == 'Submitted' ||
              req['status'] == 'Needs Correction')
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FlowButton(
                label: 'Cancel request',
                danger: true,
                full: true,
                onTap: _cancel,
              ),
            ),
        ],
      ),
    );
  }

  Widget _attachments(Map<String, dynamic> req) {
    final atts =
        List<Map<String, dynamic>>.from((req['attachments'] as List?) ?? []);
    final canAdd = _uploadable.contains(req['status']);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                  'Attachments (${atts.length})',
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w800)),
              if (canAdd)
                _uploading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : TextButton.icon(
                        onPressed: _addFile,
                        icon: const Icon(Icons.upload_file, size: 18),
                        label: const Text('Add file',
                            style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppTokens.primary)),
                      ),
            ],
          ),
          if (atts.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('No files attached yet.',
                  style: TextStyle(fontSize: 11, color: AppTokens.muted)),
            )
          else
            for (final a in atts)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: AppTokens.primarySoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                          '${a['file_name']}'
                                  .toLowerCase()
                                  .endsWith('.pdf')
                              ? Icons.picture_as_pdf_outlined
                              : Icons.image_outlined,
                          color: AppTokens.primary,
                          size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${a['file_name']}',
                              style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700)),
                          Text(
                              '${(((a['size_bytes'] ?? 0) as int) / 1024).toStringAsFixed(0)} KB',
                              style: const TextStyle(
                                  fontSize: 9,
                                  color: AppTokens.muted)),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Download',
                      onPressed: () => _download(a),
                      icon: const Icon(Icons.download_outlined,
                          color: AppTokens.primary),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _step(Map<String, dynamic> h, bool current, bool hasNext) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: current ? AppTokens.primary : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: AppTokens.primary, width: 2),
              ),
              child: Icon(
                  current ? Icons.search : Icons.check,
                  size: 14,
                  color: current ? Colors.white : AppTokens.primary),
            ),
            if (hasNext)
              Container(
                  width: 2, height: 30, color: const Color(0xFFDCE2E8)),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${h['new_status']}',
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700)),
              if (h['created_at'] != null)
                Text('${h['created_at']}',
                    style: const TextStyle(
                        fontSize: 9, color: AppTokens.muted)),
              if ((h['remarks'] ?? '') != '')
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 8),
                  child: Text('${h['remarks']}',
                      style: const TextStyle(
                          fontSize: 10, color: AppTokens.muted)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Detail {
  _Detail(this.detail, this.history);
  final Map<String, dynamic> detail;
  final List<Map<String, dynamic>> history;
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen(
      {super.key, required this.api, required this.onNavigate});
  final ApiClient api;
  final ResidentNav onNavigate;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<_Notifs> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_Notifs> _load() async {
    final res = await widget.api.get('/api/notifications');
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
      } catch (_) {}
      if (mounted) setState(() => _future = _load());
    }
    final rid = n['request_id'];
    if (rid != null && mounted) {
      widget.onNavigate('detail', requestId: rid as int);
    }
  }

  Future<void> _markAll() async {
    await widget.api.post('/api/notifications/read-all', {});
    if (mounted) setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MobileHeader(
            title: 'Notifications',
            back: true,
            onBack: () => widget.onNavigate('home')),
        Expanded(
          child: FutureBuilder<_Notifs>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: LoadError(
                    message: 'Could not load notifications.',
                    onRetry: () => setState(() => _future = _load()),
                  ),
                );
              }
              final items = snap.data!.items;
              if (items.isEmpty) {
                return const EmptyState(
                  icon: Icons.notifications_outlined,
                  text: 'No notifications yet.',
                );
              }
              return SingleChildScrollView(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Eyebrow('${snap.data!.unread} unread'),
                        TextButton(
                          onPressed: _markAll,
                          child: const Text('Mark all as read',
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTokens.primary)),
                        ),
                      ],
                    ),
                    for (final n in items) _row(n),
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
    final unread = n['is_read'] != true;
    return GestureDetector(
      onTap: () => _open(n),
      child: Container(
        padding:
            const EdgeInsets.symmetric(vertical: 15, horizontal: 4),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppTokens.border)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: AppTokens.primarySoft,
                  borderRadius: BorderRadius.circular(10)),
              child: const Icon(Icons.notifications_outlined,
                  color: AppTokens.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('${n['title']}',
                            style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700)),
                      ),
                      if (unread)
                        Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                                color: AppTokens.primary,
                                shape: BoxShape.circle)),
                    ],
                  ),
                  Text('${n['body']}',
                      style: const TextStyle(
                          fontSize: 11, color: AppTokens.muted)),
                  Text('${n['created_at'] ?? ''}',
                      style: const TextStyle(
                          fontSize: 9, color: AppTokens.muted)),
                ],
              ),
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

class ProfileScreen extends StatelessWidget {
  const ProfileScreen(
      {super.key, required this.session, required this.onNavigate});
  final AuthSession session;
  final ResidentNav onNavigate;

  String get _name =>
      session.profile?['full_name'] as String? ?? 'Resident';
  String get _email => session.user?['email'] as String? ?? '';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const MobileHeader(title: 'Profile'),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 31,
                  backgroundColor: const Color(0xFFE3E0FF),
                  child: Text(
                      _name.isEmpty
                          ? 'R'
                          : _name.split(' ').map((p) => p[0]).join(),
                      style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppTokens.primaryDark)),
                ),
                const SizedBox(height: 8),
                Text(_name,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
                Text(_email,
                    style: const TextStyle(
                        fontSize: 11, color: AppTokens.muted)),
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      _row(Icons.home_outlined, 'Address',
                          '${session.profile?['address'] ?? '-'}'),
                      const Divider(height: 1),
                      _row(Icons.phone_outlined, 'Contact number',
                          '${session.profile?['contact_number'] ?? '-'}'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                ListTile(
                  leading: const Icon(Icons.logout,
                      color: AppTokens.red),
                  title: const Text('Log out',
                      style: TextStyle(
                          fontSize: 12, color: AppTokens.red)),
                  trailing: const Icon(Icons.chevron_right,
                      color: AppTokens.muted),
                  onTap: () => session.signOut(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(IconData icon, String small, String strong) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: AppTokens.primary),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(small,
                      style: const TextStyle(
                          fontSize: 9, color: AppTokens.muted)),
                  Text(strong,
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ],
        ),
      );
}
