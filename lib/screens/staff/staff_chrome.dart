// Staff chrome: sidebar + header + API-driven data table.
import 'package:flutter/material.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';

class StaffSidebar extends StatelessWidget {
  const StaffSidebar(
      {super.key,
      required this.active,
      required this.onNavigate,
      required this.displayName,
      required this.roleLabel,
      required this.onSignOut});
  final String active;
  final ValueChanged<String> onNavigate;
  final String displayName;
  final String roleLabel;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    Widget item(String key, IconData icon, String label) {
      final isActive = active == key ||
          (active == 'review' && key == 'requests') ||
          (active == 'resident-detail' && key == 'residents');
      return GestureDetector(
        onTap: () => onNavigate(key),
        child: Container(
          height: 45,
          padding: const EdgeInsets.symmetric(horizontal: 11),
          decoration: BoxDecoration(
            color: isActive ? AppTokens.primarySoft : Colors.transparent,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Row(
            children: [
              Icon(icon,
                  size: 22,
                  color: isActive
                      ? AppTokens.primary
                      : const Color(0xFF576573)),
              const SizedBox(width: 11),
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 12,
                        color: isActive
                            ? AppTokens.primary
                            : const Color(0xFF576573),
                        fontWeight: isActive
                            ? FontWeight.w800
                            : FontWeight.w400)),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      width: 242,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(18, 26, 18, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: FlowLogo(),
          ),
          const SizedBox(height: 33),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 11),
            child: Text('WORKSPACE',
                style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                    color: Color(0xFF9099A3))),
          ),
          const SizedBox(height: 9),
          item('overview', Icons.space_dashboard_outlined, 'Overview'),
          item('requests', Icons.description_outlined, 'Requests'),
          item('residents', Icons.groups_outlined, 'Residents'),
          item('documents', Icons.folder_open_outlined, 'Document Types'),
          item('reports', Icons.bar_chart_outlined, 'Reports'),
          const SizedBox(height: 24),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 11),
            child: Text('MANAGEMENT',
                style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                    color: Color(0xFF9099A3))),
          ),
          const SizedBox(height: 9),
          item('staff', Icons.admin_panel_settings_outlined, 'Staff & Roles'),
          item('audit', Icons.history_outlined, 'Audit Logs'),
          item('settings', Icons.settings_outlined, 'Settings'),
          const Spacer(),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF7F5FB),
              borderRadius: BorderRadius.circular(17),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: const Color(0xFFEDEDF7),
                  child: Text(_initials(displayName),
                      style: const TextStyle(fontSize: 8)),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(displayName,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700)),
                      Text(roleLabel,
                          style: const TextStyle(
                              fontSize: 9, color: AppTokens.muted)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Sign out',
                  onPressed: onSignOut,
                  icon: const Icon(Icons.logout,
                      size: 18, color: AppTokens.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _initials(String name) {
    final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'S';
    return ((parts.first[0]) +
            (parts.length > 1 ? parts.last[0] : ''))
        .toUpperCase();
  }
}

class StaffHeader extends StatelessWidget {
  const StaffHeader(
      {super.key, required this.title, required this.subtitle, this.onMenu});
  final String title;
  final String subtitle;
  final VoidCallback? onMenu;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 38, vertical: 20),
      color: Colors.white.withValues(alpha: 0.82),
      child: Row(
        children: [
          if (onMenu != null) ...[
            IconButton(
              tooltip: 'Open navigation',
              onPressed: onMenu,
              icon: const Icon(Icons.menu),
            ),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 21, fontWeight: FontWeight.w800)),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 11, color: AppTokens.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Queue table driven by GET /api/requests items (never mock data).
class StaffTable extends StatelessWidget {
  const StaffTable({super.key, required this.rows, required this.onOpen});
  final List<Map<String, dynamic>> rows;
  final void Function(int id) onOpen;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowColor:
            const WidgetStatePropertyAll(Color(0xFFFAF9FC)),
        columns: const [
          DataColumn(label: _Th('Reference no.')),
          DataColumn(label: _Th('Resident')),
          DataColumn(label: _Th('Document type')),
          DataColumn(label: _Th('Status')),
          DataColumn(label: _Th('Updated')),
          DataColumn(label: Text('')),
        ],
        rows: [
          for (final r in rows)
            DataRow(
              onSelectChanged: (_) => onOpen(r['id'] as int),
              cells: [
                DataCell(Text('${r['reference_number']}',
                    style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppTokens.primaryDark))),
                DataCell(Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 13,
                      backgroundColor: const Color(0xFFEEECFF),
                      child: Text(
                          _initials(_residentName(r)),
                          style: const TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.w800,
                              color: AppTokens.primary)),
                    ),
                    const SizedBox(width: 8),
                    Text(_residentName(r),
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w600)),
                  ],
                )),
                DataCell(Text('${r['document_type'] ?? '-'}',
                    style: const TextStyle(fontSize: 11))),
                DataCell(ApiStatusChip('${r['status']}')),
                DataCell(Text(_shortDate('${r['updated_at'] ?? ''}'),
                    style: const TextStyle(
                        fontSize: 11, color: Color(0xFF485664)))),
                const DataCell(Icon(Icons.chevron_right,
                    color: Color(0xFF8A96A2))),
              ],
            ),
        ],
      ),
    );
  }

  String _residentName(Map<String, dynamic> r) {
    final res = r['resident'];
    if (res is Map) {
      final name = res['full_name'];
      if (name != null && '$name'.isNotEmpty) return '$name';
      final email = res['email'];
      if (email != null && '$email'.isNotEmpty) return '$email';
    }
    return 'Resident #${r['resident_user_id'] ?? '?'}';
  }

  String _initials(String name) => name
      .split(' ')
      .where((p) => p.isNotEmpty)
      .map((p) => p[0])
      .take(2)
      .join()
      .toUpperCase();

  String _shortDate(String iso) {
    if (iso.isEmpty) return '-';
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }
}

class _Th extends StatelessWidget {
  const _Th(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    return Text(text.toUpperCase(),
        style: const TextStyle(
            fontSize: 9,
            color: Color(0xFF79848E),
            letterSpacing: 0.5,
            fontWeight: FontWeight.w700));
  }
}

class Panel extends StatelessWidget {
  const Panel(
      {super.key,
      required this.title,
      this.subtitle,
      this.action,
      required this.child});
  final String title;
  final String? subtitle;
  final Widget? action;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final sub = subtitle;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTokens.primaryDark.withValues(alpha: 0.065),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            decoration: const BoxDecoration(
              border: Border(
                  bottom: BorderSide(color: Color(0xFFF0EEF2))),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800)),
                      sub == null
                          ? const SizedBox.shrink()
                          : Text(sub,
                              style: const TextStyle(
                                  fontSize: 10, color: AppTokens.muted)),
                    ],
                  ),
                ),
                action ?? const SizedBox.shrink(),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}
