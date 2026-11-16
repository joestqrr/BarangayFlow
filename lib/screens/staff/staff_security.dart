// IT 107 admin security monitoring dashboard.
//
// Read-only by construction: this screen only calls GET endpoints. It never
// renders HTML from log data, so an attacker's `<script>` tag appears as
// text, not code.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/figma_motion.dart';
import '../../widgets/common.dart';
import 'staff_chrome.dart';

const _eventTypes = [
  'REGISTERED',
  'ACCOUNT_VERIFIED',
  'LOGIN_SUCCESS',
  'LOGIN_FAILED',
  'OTP_SENT',
  'OTP_FAILED',
  'LOCKOUT_TIER_1',
  'LOCKOUT_TIER_2',
  'LOCKOUT_TIER_3',
  'IP_BLOCKED',
  'ALERT_EMAIL_SENT',
  'RESET_REQUESTED',
  'PASSWORD_CHANGED',
  'CAPTCHA_FAILED',
  'CSRF_REJECTED',
  'ADMIN_VIEWED_DASHBOARD',
  'ADMIN_ACCESS_DENIED',
];

class StaffSecurityPage extends StatefulWidget {
  const StaffSecurityPage({super.key, required this.api});

  final ApiClient api;

  @override
  State<StaffSecurityPage> createState() => _StaffSecurityPageState();
}

class _StaffSecurityPageState extends State<StaffSecurityPage> {
  Map<String, dynamic>? _data;
  String? _error;
  bool _loading = true;
  bool _denied = false;
  bool _refreshing = false;
  Timer? _timer;

  final _username = TextEditingController();
  final _ip = TextEditingController();
  final _start = TextEditingController();
  final _end = TextEditingController();
  String? _eventType;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => _refreshLive());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _username.dispose();
    _ip.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _denied = false;
    });
    try {
      final body = await widget.api.get(
        '/api/admin/security/dashboard',
        query: _query(),
      );
      if (!mounted) return;
      setState(() {
        _data = Map<String, dynamic>.from(body['data'] as Map);
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _denied = e.status == 403;
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load the security dashboard.';
        _loading = false;
      });
    }
  }

  Map<String, String> _query() {
    final query = <String, String>{};
    if (_username.text.trim().isNotEmpty) {
      query['username'] = _username.text.trim();
    }
    if (_ip.text.trim().isNotEmpty) query['ip_address'] = _ip.text.trim();
    if (_start.text.trim().isNotEmpty) query['start'] = _start.text.trim();
    if (_end.text.trim().isNotEmpty) query['end'] = _end.text.trim();
    if (_eventType != null && _eventType!.isNotEmpty) {
      query['event_type'] = _eventType!;
    }
    return query;
  }

  Future<void> _refreshLive() async {
    if (_refreshing || !mounted) return;
    _refreshing = true;
    try {
      final body = await widget.api.get('/api/admin/security/live');
      if (!mounted) return;
      setState(() {
        _data = Map<String, dynamic>.from(body['data'] as Map);
        _error = null;
        _denied = false;
      });
    } on ApiException catch (e) {
      // The 60-second poll keeps the last good snapshot; it only surfaces a
      // revoked/denied session, never a transient network error.
      if (e.status == 401 || e.status == 403) {
        if (mounted) setState(() => _error = e.message);
      }
    } catch (_) {
      // ignore
    } finally {
      _refreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          children: [
            ShimmerCard(height: 90, radius: 18),
            SizedBox(height: 12),
            ShimmerCard(height: 210, radius: 18),
            SizedBox(height: 12),
            ShimmerCard(height: 260, radius: 18),
          ],
        ),
      );
    }
    if (_denied) {
      return _panel(
        title: 'Access denied',
        child: Text(
          'Only an administrator can open the security dashboard. '
          'This attempt was written to the activity log.',
          style: TextStyle(
            fontSize: AppTokens.fsBody,
            color: AppColors.of(context).muted,
          ),
        ),
      );
    }
    if (_data == null) {
      return _panel(
        title: 'Security monitoring',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_error ?? 'Could not load the dashboard.'),
            const SizedBox(height: 12),
            FlowButton(label: 'Try again', onTap: _load),
          ],
        ),
      );
    }

    final data = _data!;
    final summary = Map<String, dynamic>.from(data['summary'] as Map);
    final hourly = (data['hourly_failures'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final topIps = (data['top_ips'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final flags = (data['flags'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final events = (data['events'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        staffGutter(context),
        10,
        staffGutter(context),
        32,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Eyebrow('Read-only'),
                    Text(
                      'Security monitoring',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '${data['window'] ?? 'Last 24 hours'} · generated '
                      '${data['generated_at'] ?? ''} · refreshes every 60 s',
                      style: TextStyle(
                        fontSize: AppTokens.fsSmall,
                        color: AppColors.of(context).muted,
                      ),
                    ),
                  ],
                ),
              ),
              FlowButton(
                label: 'Refresh',
                icon: Icons.refresh,
                ghost: true,
                onTap: _load,
              ),
            ],
          ),
          const SizedBox(height: 16),
          _summaryCards(summary),
          const SizedBox(height: 16),
          _panel(
            title: 'Failed log-ins per hour (last 24 hours)',
            child: _hourlyChart(hourly),
          ),
          const SizedBox(height: 16),
          _panel(
            title: 'Top IP addresses',
            child: topIps.isEmpty
                ? _empty('No failed log-ins in the last 24 hours.')
                : Column(
                    children: [
                      for (final row in topIps) _topIpRow(row),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          _panel(
            title: 'Flags from the monitoring script',
            child: flags.isEmpty
                ? _empty(
                    'No flags yet. Run: python scripts/monitor.py',
                  )
                : Column(
                    children: [
                      for (final flag in flags) _flagRow(flag),
                    ],
                  ),
          ),
          const SizedBox(height: 16),
          _panel(
            title: 'Recent events',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _filters(),
                const SizedBox(height: 10),
                if (events.isEmpty)
                  _empty('No events match these filters.')
                else
                  for (final event in events) _eventRow(event),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryCards(Map<String, dynamic> summary) {
    final cards = [
      ('Successful log-ins', summary['logins_success'], Icons.login),
      ('Failed log-ins', summary['logins_failed'], Icons.login_outlined),
      ('Accounts locked now', summary['accounts_locked'], Icons.lock_outline),
      ('IPs blocked now', summary['ips_blocked'], Icons.block),
      ('OTPs sent', summary['otps_sent'], Icons.mark_email_read_outlined),
      ('OTPs failed', summary['otps_failed'], Icons.report_gmailerrorred),
      ('Alert emails sent', summary['alerts_sent'], Icons.notifications_active_outlined),
    ];
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final card in cards)
          SizedBox(
            width: 156,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.of(context).surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.of(context).border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(card.$3, size: 18, color: AppColors.of(context).primary),
                  const SizedBox(height: 8),
                  Text(
                    '${card.$2 ?? 0}',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    card.$1,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.of(context).muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _hourlyChart(List<Map<String, dynamic>> hourly) {
    final max = hourly.fold<int>(
      1,
      (value, row) => (row['count'] as num? ?? 0).toInt() > value
          ? (row['count'] as num).toInt()
          : value,
    );
    final c = AppColors.of(context);
    return SizedBox(
      height: 180,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < hourly.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Tooltip(
                          message:
                              '${hourly[i]['hour']} · ${hourly[i]['count']} failures',
                          child: Container(
                            height: 4 +
                                (120 *
                                    (hourly[i]['count'] as num? ?? 0).toInt() /
                                    max),
                            decoration: BoxDecoration(
                              color: (hourly[i]['count'] as num? ?? 0) > 0
                                  ? c.red
                                  : c.border,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 12,
                      child: Text(
                        i % 4 == 0 ? '${hourly[i]['hour']}' : '',
                        style: TextStyle(fontSize: 9, color: c.muted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _topIpRow(Map<String, dynamic> row) {
    final blocked = row['blocked'] == true;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${row['ip_address']}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
          Text(
            '${row['failures']} failures',
            style: TextStyle(
              fontSize: AppTokens.fsSmall,
              color: AppColors.of(context).muted,
            ),
          ),
          const SizedBox(width: 10),
          _pill(
            blocked ? 'Blocked' : 'Watching',
            blocked ? AppColors.of(context).red : AppColors.of(context).orange,
          ),
        ],
      ),
    );
  }

  Widget _flagRow(Map<String, dynamic> flag) {
    final high = flag['severity'] == 'HIGH';
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _pill(
            '${flag['severity'] ?? ''}',
            high ? c.red : c.orange,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${flag['pattern']} · ${flag['target']}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if ((flag['details'] ?? '').toString().isNotEmpty)
                  Text(
                    '${flag['details']}',
                    style: TextStyle(
                      fontSize: AppTokens.fsSmall,
                      color: c.muted,
                    ),
                  ),
              ],
            ),
          ),
          Text(
            '${flag['date'] ?? ''}',
            style: TextStyle(fontSize: 10, color: c.muted),
          ),
        ],
      ),
    );
  }

  Widget _eventRow(Map<String, dynamic> event) {
    final c = AppColors.of(context);
    final username = '${event['username_typed'] ?? '—'}';
    final ip = '${event['ip_address'] ?? '—'}';
    final details = '${event['details'] ?? ''}';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.borderSoft)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${event['event_type'] ?? ''}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${event['created_at_ph'] ?? ''}',
                style: TextStyle(fontSize: 10, color: c.muted),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '$username · $ip',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: c.muted),
          ),
          if (details.isNotEmpty)
            Text(
              details,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: c.muted),
            ),
        ],
      ),
    );
  }

  Widget _filters() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 150,
          child: TextField(
            controller: _username,
            decoration: const InputDecoration(
              hintText: 'Username',
              isDense: true,
            ),
            style: const TextStyle(fontSize: 12),
          ),
        ),
        SizedBox(
          width: 140,
          child: TextField(
            controller: _ip,
            decoration: const InputDecoration(
              hintText: 'IP address',
              isDense: true,
            ),
            style: const TextStyle(fontSize: 12),
          ),
        ),
        SizedBox(
          width: 130,
          child: TextField(
            controller: _start,
            decoration: const InputDecoration(
              hintText: 'Start YYYY-MM-DD',
              isDense: true,
            ),
            style: const TextStyle(fontSize: 12),
          ),
        ),
        SizedBox(
          width: 130,
          child: TextField(
            controller: _end,
            decoration: const InputDecoration(
              hintText: 'End YYYY-MM-DD',
              isDense: true,
            ),
            style: const TextStyle(fontSize: 12),
          ),
        ),
        SizedBox(
          width: 200,
          child: DropdownButtonFormField<String>(
            initialValue: _eventType,
            isExpanded: true,
            decoration: const InputDecoration(
              hintText: 'All event types',
              isDense: true,
            ),
            style: const TextStyle(fontSize: 12),
            items: [
              const DropdownMenuItem<String>(value: '', child: Text('All events')),
              for (final type in _eventTypes)
                DropdownMenuItem<String>(value: type, child: Text(type)),
            ],
            onChanged: (value) => setState(() => _eventType = value),
          ),
        ),
        FlowButton(label: 'Apply filters', onTap: _load),
      ],
    );
  }

  Widget _pill(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }

  Widget _empty(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        message,
        style: TextStyle(
          fontSize: AppTokens.fsSmall,
          color: AppColors.of(context).muted,
        ),
      ),
    );
  }

  Widget _panel({required String title, required Widget child}) {
    final c = AppColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}
