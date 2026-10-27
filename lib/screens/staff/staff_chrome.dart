// Staff chrome — exact Figma v2: sidebar 240px, header, table, panel.
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';

/// Responsive horizontal gutter for the staff workspace. Desktop keeps the
/// full 36–38px design gutter; phones tighten it so panels aren't squeezed
/// into a sliver next to the side nav.
double staffGutter(BuildContext context) {
  final w = MediaQuery.of(context).size.width;
  if (w < 600) return 16;
  if (w < 900) return 26;
  return 38;
}

class StaffSidebar extends StatelessWidget {
  const StaffSidebar(
      {super.key,
      required this.active,
      required this.onNavigate,
      required this.displayName,
      required this.roleLabel,
      required this.onSignOut,
      this.queueTotal});
  final String active;
  final ValueChanged<String> onNavigate;
  final String displayName;
  final String roleLabel;
  final VoidCallback onSignOut;
  /// Live queue total for the Requests badge. Null/absent/zero hides it —
  /// never a hardcoded number.
  final Future<int>? queueTotal;

  /// Sidebar item keys in exact display order — the sliding highlight pill
  /// positions itself from this index.
  static const _sidebarKeys = [
    'overview',
    'requests',
    'residents',
    'documents',
    'reports',
    'staff',
    'audit',
    'settings',
  ];

  String? _activeKey() {
    // Sub-views keep their owning sidebar item lit (see _item's isActive).
    if (active == 'review') return 'requests';
    if (active == 'resident-detail') return 'residents';
    if (_sidebarKeys.contains(active)) return active;
    return null; // e.g. the inbox — no sidebar item should stay lit
  }

  /// Vertical offset of the highlight pill for sidebar item [idx].
  /// Layout is uniform: items are 44px tall with a 5px bottom margin
  /// (49px pitch); the two section labels are fixed 20px, and 25px
  /// separates the two sections. Exact numbers keep the pill aligned.
  double _pillTop(int idx) {
    const pitch = 49.0;
    const labelH = 20.0;
    const sectionGap = 25.0;
    const workspaceCount = 5; // overview .. reports
    if (idx < workspaceCount) return labelH + idx * pitch;
    final start = labelH + workspaceCount * pitch + sectionGap + labelH;
    return start + (idx - workspaceCount) * pitch;
  }

  @override
  Widget build(BuildContext context) {
    // Material ancestor required: without one, Flutter falls back to the
    // WidgetsApp default text style (yellow underline under every Text).
    // The sidebar sits beside — not inside — the content Scaffold.
    return Material(
      color: Colors.white,
      child: Container(
        width: 240,
        padding: const EdgeInsets.fromLTRB(17, 26, 17, 17),
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Color(0x381E293B),
              blurRadius: 35,
              offset: Offset(8, 0),
              spreadRadius: -24,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: FlowLogo(),
            ),
            const SizedBox(height: 24),
            Expanded(
              child: SingleChildScrollView(
                child: Builder(builder: (context) {
                  final key = _activeKey();
                  final idx = key == null ? -1 : _sidebarKeys.indexOf(key);
                  return SizedBox(
                    width: double.infinity,
                    child: Stack(
                      children: [
                        // The light-blue highlight pill: ONE widget that
                        // slides to the active item, instead of each item
                        // fading its own pill in/out.
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 280),
                          curve: AppTokens.ease,
                          top: idx < 0 ? _pillTop(0) : _pillTop(idx),
                          height: 44,
                          left: 0,
                          right: 0,
                          child: AnimatedOpacity(
                            duration: const Duration(milliseconds: 180),
                            opacity: idx < 0 ? 0.0 : 1.0,
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppTokens.primarySoft,
                                borderRadius: BorderRadius.circular(15),
                              ),
                            ),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _NavLabel('Workspace'),
                            const SizedBox(height: 0),
                            _item('overview', Icons.space_dashboard_outlined, Icons.space_dashboard, 'Overview', null),
                            _item('requests', Icons.description_outlined, Icons.description, 'Requests',
                                QueueCountBadge(future: queueTotal)),
                            _item('residents', Icons.groups_outlined, Icons.groups, 'Residents', null),
                            _item('documents', Icons.folder_open_outlined, Icons.folder_open, 'Document Types', null),
                            _item('reports', Icons.bar_chart_outlined, Icons.bar_chart, 'Reports', null),
                            const SizedBox(height: 25),
                            const _NavLabel('Management'),
                            _item('staff', Icons.admin_panel_settings_outlined, Icons.admin_panel_settings, 'Staff & Roles', null),
                            _item('audit', Icons.history_outlined, Icons.history, 'Audit Logs', null),
                            _item('settings', Icons.settings_outlined, Icons.settings, 'Settings', null),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(8, 15, 8, 2),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppTokens.border)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppTokens.primarySoft,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    alignment: Alignment.center,
                    child: Text(_initials(displayName),
                        style: const TextStyle(
                            fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: AppTokens.primaryDark)),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(displayName,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                        Text(roleLabel, style: const TextStyle(fontSize: AppTokens.fsEyebrow, color: AppTokens.muted)),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Account',
                    icon: const Icon(Icons.more_vert,
                        size: 20, color: AppTokens.muted),
                    onSelected: (v) {
                      if (v == 'settings') onNavigate('settings');
                      if (v == 'signout') onSignOut();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                          value: 'settings', child: Text('Settings')),
                      PopupMenuItem(
                          value: 'signout', child: Text('Sign out')),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _item(String key, IconData outlined, IconData filled, String label, Widget? badge) {
    final isActive = active == key ||
        (active == 'review' && key == 'requests') ||
        (active == 'resident-detail' && key == 'residents');
    return _SidebarItem(
      active: isActive,
      icon: isActive ? filled : outlined,
      label: label,
      badge: badge,
      onTap: () {
        HapticFeedback.selectionClick();
        onNavigate(key);
      },
    );
  }

  String _initials(String name) {
    final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'S';
    return ((parts.first[0]) + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }
}

class _SidebarItem extends StatefulWidget {
  const _SidebarItem({required this.active, required this.icon, required this.label, this.badge, required this.onTap});
  final bool active;
  final IconData icon;
  final String label;
  final Widget? badge;
  final VoidCallback onTap;
  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hover = false;
  @override
  Widget build(BuildContext context) {
    final Color iconTarget = widget.active
        ? AppTokens.primary
        : (_hover ? AppTokens.primary : const Color(0xFF667085));
    final Color labelTarget = widget.active
        ? AppTokens.primary
        : (_hover ? AppTokens.primary : const Color(0xFF667085));
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: Semantics(
          button: true,
          selected: widget.active,
          child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: AppTokens.ease,
          height: 44,
          margin: const EdgeInsets.only(bottom: 5),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          // The active light-blue pill now slides behind items (the Stack
          // in StaffSidebar) — items only tint on hover.
          decoration: BoxDecoration(
            color: widget.active
                ? Colors.transparent
                : (_hover ? const Color(0xFFF7F6FF) : Colors.transparent),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Row(
            children: [
              // Icon color lerps instead of snapping.
              TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: iconTarget),
                duration: const Duration(milliseconds: 250),
                curve: AppTokens.ease,
                builder: (_, color, __) =>
                    Icon(widget.icon, size: 22, color: color),
              ),
              const SizedBox(width: 11),
              Expanded(
                // Label color/weight eases instead of snapping.
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 250),
                  curve: AppTokens.ease,
                  style: TextStyle(
                      fontSize: AppTokens.fsSmall,
                      color: labelTarget,
                      fontWeight: widget.active ? FontWeight.w800 : FontWeight.w400),
                  child: Text(widget.label),
                ),
              ),
              if (widget.badge != null) widget.badge!,
            ],
          ),
          ),
        ),
      ),
    );
  }
}

class _NavLabel extends StatelessWidget {
  const _NavLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    // Exactly 20px tall so the sliding highlight pill's vertical offsets
    // in StaffSidebar stay exact regardless of font metrics.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: SizedBox(
        height: 10,
        child: Text(text.toUpperCase(),
            style: const TextStyle(
                fontSize: AppTokens.fsEyebrow, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: AppTokens.thFg)),
      ),
    );
  }
}

/// Live queue-total badge for the Requests nav item. Shows nothing while
/// loading, on error, or when the queue is empty — never a stale number.
class QueueCountBadge extends StatelessWidget {
  const QueueCountBadge({super.key, this.future});
  final Future<int>? future;
  @override
  Widget build(BuildContext context) {
    if (future == null) return const SizedBox.shrink();
    return FutureBuilder<int>(
      future: future,
      builder: (context, snap) {
        if (!snap.hasData || (snap.data ?? 0) <= 0) {
          return const SizedBox.shrink();
        }
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFEFEEEB),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text('${snap.data}',
              style: const TextStyle(fontSize: AppTokens.fsEyebrow, color: AppTokens.iconBtnFg)),
        );
      },
    );
  }
}

class StaffHeader extends StatelessWidget {
  const StaffHeader(
      {super.key,
      required this.title,
      required this.subtitle,
      this.onMenu,
      this.onSearch,
      this.searchCtl,
      this.onBack,
      this.onNotifications,
      this.hasUnread = false});
  final String title;
  final String subtitle;
  final VoidCallback? onMenu;
  final ValueChanged<String>? onSearch;
  final TextEditingController? searchCtl;
  final VoidCallback? onBack;
  final VoidCallback? onNotifications;

  /// Drives the orange dot on the bell. It must reflect the real unread
  /// count (passed in by the shell) — never just "bell exists".
  final bool hasUnread;
  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 100),
          padding: EdgeInsets.symmetric(
              horizontal: staffGutter(context), vertical: 22),
          color: const Color(0xDBF6F5F1),
          child: Row(
            children: [
              if (onBack != null) ...[
                Semantics(
                  button: true,
                  label: 'Back',
                  child: GestureDetector(
                    onTap: onBack,
                    child: Container(
                      // 44×44 — header has 56px of content height, so this
                      // still fits comfortably inside the bar.
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppTokens.fieldBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.arrow_back,
                          size: 22, color: AppTokens.iconBtnFg),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              if (onMenu != null) ...[
                IconButton(tooltip: 'Open navigation', onPressed: onMenu, icon: const Icon(Icons.menu)),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -0.92, height: 1.2)),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(subtitle,
                          style: const TextStyle(fontSize: AppTokens.fsSmall, color: AppTokens.muted)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (onSearch != null || searchCtl != null)
                SizedBox(
                  width: 260,
                  child: FigmaSearchField(
                    controller: searchCtl,
                    hint: 'Search requests, residents...',
                    onSubmitted: onSearch,
                  ),
                ),
              const SizedBox(width: 10),
              MouseRegion(
                cursor: onNotifications == null
                    ? MouseCursor.defer
                    : SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: onNotifications,
                  // The unread dot is visual only — the label carries the
                  // state so the bell announces "unread" when lit.
                  child: Semantics(
                    button: true,
                    label: hasUnread
                        ? 'Notifications, unread items'
                        : 'Notifications',
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppTokens.iconBtnBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.notifications_outlined,
                              size: 22, color: AppTokens.iconBtnFg),
                        ),
                        if (hasUnread)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: AppTokens.accent,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Queue table — exact `.table-wrap table` styling.
class StaffTable extends StatefulWidget {
  const StaffTable({super.key, required this.rows, required this.onOpen});
  final List<Map<String, dynamic>> rows;
  final void Function(int id) onOpen;

  @override
  State<StaffTable> createState() => _StaffTableState();
}

class _StaffTableState extends State<StaffTable> {
  int? _hoverRow;
  @override
  Widget build(BuildContext context) {
    Widget cell(String text, {bool strong = false, Color color = const Color(0xFF596474)}) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        child: Text(text,
            style: TextStyle(
                fontSize: strong ? 9 : 10,
                fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
                color: strong ? AppTokens.primaryDark : color)),
      );
    }

    // Finite table width: a stretched Column inside a horizontal
    // scroller gets an infinite-width constraint and blows up layout
    // (blank table area). Measure the viewport first, then fix the width.
    return LayoutBuilder(
      builder: (context, c) {
        final viewport = c.maxWidth.isFinite ? c.maxWidth : 640.0;
        const minTable = 640.0;
        final tableWidth = viewport < minTable ? minTable : viewport;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(
            width: tableWidth,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
            // thead
            Container(
              color: AppTokens.thBg,
              padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 0),
              child: const Row(
                children: [
                  _Th('Reference no.', flex: 3),
                  _Th('Resident', flex: 4),
                  _Th('Document type', flex: 4),
                  _Th('Status', flex: 3),
                  _Th('Updated', flex: 3),
                  SizedBox(width: 40),
                ],
              ),
            ),
            for (int i = 0; i < widget.rows.length; i++)
              MouseRegion(
                onEnter: (_) => setState(() => _hoverRow = i),
                onExit: (_) => setState(() => _hoverRow = null),
                child: GestureDetector(
                  onTap: () => widget.onOpen(widget.rows[i]['id'] as int),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: AppTokens.ease,
                    decoration: BoxDecoration(
                      color: _hoverRow == i ? const Color(0xFFFAF9FF) : Colors.white,
                      border: const Border(top: BorderSide(color: AppTokens.border)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                            flex: 3,
                            child: cell('${widget.rows[i]['reference_number']}', strong: true)),
                        Expanded(
                          flex: 4,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
                            child: Row(
                              children: [
                                Container(
                                  width: 29,
                                  height: 29,
                                  decoration: BoxDecoration(
                                    color: AppTokens.miniAvatarBg,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(_initials(_residentName(widget.rows[i])),
                                      style: const TextStyle(
                                          fontSize: AppTokens.fsEyebrow,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF596474))),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(_residentName(widget.rows[i]),
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: AppTokens.fsSmall,
                                          fontWeight: FontWeight.w700,
                                          color: AppTokens.ink)),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                            flex: 4,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
                              child: Text('${widget.rows[i]['document_type'] ?? '-'}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: AppTokens.fsSmall, color: Color(0xFF596474))),
                            )),
                        Expanded(
                          flex: 3,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                            child: ApiStatusChip('${widget.rows[i]['status']}'),
                          ),
                        ),
                        Expanded(
                            flex: 3,
                            child: cell(_shortDate('${widget.rows[i]['updated_at'] ?? ''}'))),
                        const SizedBox(
                          width: 40,
                          child: Icon(Icons.chevron_right, color: Color(0xFF9AA2AD), size: 20),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        );
      },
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
    final d = parseServerStamp(iso);
    if (d == null) return iso;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${months[d.month - 1]} ${d.day}, ${d.year}';
  }
}

class _Th extends StatelessWidget {
  const _Th(this.text, {this.flex = 1});
  final String text;
  final int flex;
  @override
  Widget build(BuildContext context) {
    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        child: Text(text.toUpperCase(),
            style: const TextStyle(
                fontSize: AppTokens.fsEyebrow, color: AppTokens.thFg, letterSpacing: 0.56, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.title, this.subtitle, this.action, required this.child});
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
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        boxShadow: AppTokens.shadowSm,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 72),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppTokens.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(title,
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w800, letterSpacing: -0.28)),
                      if (sub != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(sub,
                              style: const TextStyle(fontSize: AppTokens.fsMeta, color: AppTokens.muted)),
                        ),
                    ],
                  ),
                ),
                if (action != null) action!,
              ],
            ),
          ),
          child,
        ],
      ),
    ).animate().fadeIn(duration: 450.ms, curve: AppTokens.ease).moveY(
        begin: 12, end: 0, duration: 450.ms, curve: AppTokens.ease);
  }
}
