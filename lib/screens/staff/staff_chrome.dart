// Staff chrome: sidebar + header + data table, prototype copy.
import 'package:flutter/material.dart';
import '../../data/mock_data.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/common.dart';

class StaffSidebar extends StatelessWidget {
  const StaffSidebar(
      {super.key, required this.active, required this.onNavigate});
  final String active;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    Widget item(String key, IconData icon, String label,
        {String? badge}) {
      final isActive = active == key || (active == 'review' && key == 'requests');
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
              if (badge != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8EDF3),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(badge,
                      style: const TextStyle(fontSize: 9)),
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
          item('requests', Icons.description_outlined, 'Requests', badge: '12'),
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
            child: const Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor: Color(0xFFEDEDF7),
                  child: Text('AR', style: TextStyle(fontSize: 8)),
                ),
                SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Alex Rivera',
                          style: TextStyle(
                              fontSize: 11, fontWeight: FontWeight.w700)),
                      Text('Barangay Staff',
                          style: TextStyle(
                              fontSize: 9, color: AppTokens.muted)),
                    ],
                  ),
                ),
                Icon(Icons.more_vert, size: 18, color: AppTokens.muted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class StaffHeader extends StatelessWidget {
  const StaffHeader({super.key, required this.title, required this.subtitle});
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 38, vertical: 20),
      color: Colors.white.withValues(alpha: 0.82),
      child: Row(
        children: [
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
          Container(
            width: 260,
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTokens.border),
            ),
            child: const Row(
              children: [
                Icon(Icons.search, size: 20, color: Color(0xFF778391)),
                SizedBox(width: 8),
                Expanded(
                  child: Text('Search requests, residents...',
                      style: TextStyle(
                          fontSize: 12, color: Color(0xFF778391))),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Stack(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F6FA),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.notifications_outlined,
                    color: Color(0xFF34495F)),
              ),
              Positioned(
                right: 7,
                top: 7,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: AppTokens.red,
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class StaffTable extends StatelessWidget {
  const StaffTable(
      {super.key, required this.onOpen, this.rows, this.compact = false});
  final VoidCallback onOpen;
  final List<MockRequest>? rows;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final data = (rows ?? MockData.requests)
        .take(compact ? 5 : 99)
        .toList();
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
          for (final r in data)
            DataRow(
              onSelectChanged: (_) => onOpen(),
              cells: [
                DataCell(Text(r.ref,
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
                      child: Text(MockData.initials(r.resident),
                          style: const TextStyle(
                              fontSize: 8,
                              fontWeight: FontWeight.w800,
                              color: AppTokens.primary)),
                    ),
                    const SizedBox(width: 8),
                    Text(r.resident,
                        style: const TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w600)),
                  ],
                )),
                DataCell(Text(r.type,
                    style: const TextStyle(fontSize: 11))),
                DataCell(StatusChip(r.status)),
                DataCell(Text(r.updated,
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
