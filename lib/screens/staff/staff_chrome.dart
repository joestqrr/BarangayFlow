// Staff chrome — exact Figma v2: sidebar 240px, header, table, panel.
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../api/workflow.dart';
import '../../theme/app_colors.dart';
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

class StaffSidebar extends StatefulWidget {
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

  @override
  State<StaffSidebar> createState() => _StaffSidebarState();
}

class _StaffSidebarState extends State<StaffSidebar> {
  /// The ONE hovered row. Hover used to live in each row's own State, which
  /// let a fast pointer sweep leave several rows fading in/out at once — two
  /// rows could look hovered simultaneously. One owner makes that impossible,
  /// and it also survives a missed onExit from the row being left.
  String? _hoverKey;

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
    'security',
    'settings',
  ];

  void _setHover(String key, bool on) {
    if (on) {
      if (_hoverKey == key) return;
      setState(() => _hoverKey = key);
      return;
    }
    // A late exit from the row we already left must not clear the row the
    // pointer is actually on now.
    if (_hoverKey != key) return;
    setState(() => _hoverKey = null);
  }

  String? _activeKey() {
    // Sub-views keep their owning sidebar item lit (see _item's isActive).
    final active = widget.active;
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
    final c = AppColors.of(context);
    // Material ancestor required: without one, Flutter falls back to the
    // WidgetsApp default text style (yellow underline under every Text).
    // The sidebar sits beside — not inside — the content Scaffold.
    return Material(
      color: c.surface,
      child: Container(
        width: 240,
        padding: const EdgeInsets.fromLTRB(17, 26, 17, 17),
        decoration: BoxDecoration(
          color: c.surface,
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
                                color: c.primarySoft,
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
                                QueueCountBadge(future: widget.queueTotal)),
                            _item('residents', Icons.groups_outlined, Icons.groups, 'Residents', null),
                            _item('documents', Icons.folder_open_outlined, Icons.folder_open, 'Document Types', null),
                            _item('reports', Icons.bar_chart_outlined, Icons.bar_chart, 'Reports', null),
                            const SizedBox(height: 25),
                            const _NavLabel('Management'),
                            _item('staff', Icons.admin_panel_settings_outlined, Icons.admin_panel_settings, 'Staff & Roles', null),
                            _item('audit', Icons.history_outlined, Icons.history, 'Audit Logs', null),
                            _item('security', Icons.security_outlined, Icons.security, 'Security', null),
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
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.border)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: c.primarySoft,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    alignment: Alignment.center,
                    child: Text(_initials(widget.displayName),
                        style: TextStyle(
                            fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.primaryDark)),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.displayName,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                        Text(widget.roleLabel, style: TextStyle(fontSize: AppTokens.fsEyebrow, color: c.muted)),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Account',
                    icon: Icon(Icons.more_vert,
                        size: 20, color: c.muted),
                    onSelected: (v) {
                      if (v == 'settings') widget.onNavigate('settings');
                      if (v == 'signout') widget.onSignOut();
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
    final active = widget.active;
    final isActive = active == key ||
        (active == 'review' && key == 'requests') ||
        (active == 'resident-detail' && key == 'residents');
    return _SidebarItem(
      active: isActive,
      hovered: _hoverKey == key,
      icon: isActive ? filled : outlined,
      label: label,
      badge: badge,
      onHover: (on) => _setHover(key, on),
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onNavigate(key);
      },
    );
  }

  String _initials(String name) {
    final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'S';
    return ((parts.first[0]) + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.active,
    required this.hovered,
    required this.icon,
    required this.label,
    this.badge,
    required this.onTap,
    required this.onHover,
  });
  final bool active;
  final bool hovered;
  final IconData icon;
  final String label;
  final Widget? badge;
  final VoidCallback onTap;
  final ValueChanged<bool> onHover;

  /// Hover has to keep up with the cursor: 250ms read as the tint lagging
  /// behind the pointer (and let a fast sweep leave a trail of half-faded
  /// rows). 120ms is still a fade, just one the eye reads as instant.
  static const _fade = Duration(milliseconds: 120);

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    // Three states, three different looks — active (brand pill + brand text),
    // hover (neutral tint + ink text), rest (nothing + muted text). Hover used
    // to paint primarySoft/primary, i.e. the exact active colours, so hovering
    // made a second row look selected.
    final Color fg = active ? c.primary : (hovered ? c.navHoverFg : c.muted);
    // Fade to the SAME colour at zero alpha, never to Colors.transparent.
    // Colors.transparent is transparent *black*, so a lerp to/from it drags
    // the RGB through dark grey — the row flashed a muddy band while the tint
    // faded in or out, and a fast sweep left a trail of them behind the
    // pointer. Alpha-only interpolation keeps the hue fixed.
    final Color clear = c.navHover.withValues(alpha: 0);

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => onHover(true),
      onExit: (_) => onHover(false),
      // Opaque over the full 49px pitch (44px row + its 5px gap): otherwise
      // the gap is a hole in the hover area and crossing it fires exit/enter,
      // flashing the tint off for a frame.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Semantics(
          button: true,
          selected: active,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: AnimatedContainer(
              duration: _fade,
              curve: Curves.easeOut,
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              // The active pill is drawn behind items (the Stack in
              // StaffSidebar) — items only tint on hover, and that tint is
              // neutral so it can never be mistaken for the active state.
              decoration: BoxDecoration(
                color: active
                    ? clear
                    : (hovered ? c.navHover : clear),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Row(
                children: [
                  // Icon color lerps instead of snapping.
                  TweenAnimationBuilder<Color?>(
                    tween: ColorTween(end: fg),
                    duration: _fade,
                    curve: Curves.easeOut,
                    builder: (_, color, __) => Icon(icon, size: 22, color: color),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    // Label color/weight eases instead of snapping.
                    child: AnimatedDefaultTextStyle(
                      duration: _fade,
                      curve: Curves.easeOut,
                      style: TextStyle(
                          fontSize: AppTokens.fsSmall,
                          color: fg,
                          fontWeight: active ? FontWeight.w800 : FontWeight.w400),
                      child: Text(label),
                    ),
                  ),
                  if (badge != null) badge!,
                ],
              ),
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
    final c = AppColors.of(context);
    // Exactly 20px tall so the sliding highlight pill's vertical offsets
    // in StaffSidebar stay exact regardless of font metrics.
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: SizedBox(
        height: 10,
        child: Text(text.toUpperCase(),
            style: TextStyle(
                fontSize: AppTokens.fsEyebrow, fontWeight: FontWeight.w700, letterSpacing: 1.0, color: c.thFg)),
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
    final c = AppColors.of(context);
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
            color: c.fieldBg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text('${snap.data}',
              style: TextStyle(fontSize: AppTokens.fsEyebrow, color: c.iconBtnFg)),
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
      this.hasUnread = false,
      this.barangay});
  final String title;
  final String subtitle;
  final VoidCallback? onMenu;
  final ValueChanged<String>? onSearch;
  final TextEditingController? searchCtl;
  final VoidCallback? onBack;
  final VoidCallback? onNotifications;

  /// The signed-in account's barangay. Staff and admins act on exactly one
  /// queue; the badge means a wrong-tenant mistake is visible at a glance.
  final String? barangay;

  /// Drives the orange dot on the bell. It must reflect the real unread
  /// count (passed in by the shell) — never just "bell exists".
  final bool hasUnread;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          constraints: const BoxConstraints(minHeight: 100),
          padding: EdgeInsets.symmetric(
              horizontal: staffGutter(context), vertical: 22),
          color: c.scrim,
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
                        color: c.fieldBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.arrow_back,
                          size: 22, color: c.iconBtnFg),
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
                          style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (barangay != null) ...[
                BarangayBadge(name: barangay),
                const SizedBox(width: 12),
              ],
              if (onSearch != null || searchCtl != null)
                // Flexible: on a narrow window the search gives up width
                // before the title or the badge is pushed off the bar.
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 260),
                    child: FigmaSearchField(
                      controller: searchCtl,
                      hint: 'Search requests, residents...',
                      onSubmitted: onSearch,
                    ),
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
                            color: c.iconBtnBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(Icons.notifications_outlined,
                              size: 22, color: c.iconBtnFg),
                        ),
                        if (hasUnread)
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: c.accent,
                                shape: BoxShape.circle,
                                border: Border.all(color: c.onBrand, width: 2),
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
    final c = AppColors.of(context);
    Widget cell(String text, {bool strong = false, Color? color}) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
        child: Text(text,
            style: TextStyle(
                fontSize: strong ? 9 : 10,
                fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
                color: strong ? c.primaryDark : (color ?? c.inkSoft))),
      );
    }

    // Finite table width: a stretched Column inside a horizontal
    // scroller gets an infinite-width constraint and blows up layout
    // (blank table area). Measure the viewport first, then fix the width.
    return LayoutBuilder(
      builder: (context, box) {
        final viewport = box.maxWidth.isFinite ? box.maxWidth : 640.0;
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
              color: c.thBg,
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
                      color: _hoverRow == i ? c.surfaceSoft : c.surface,
                      border: Border(top: BorderSide(color: c.border)),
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
                                    color: c.miniAvatarBg,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(_initials(_residentName(widget.rows[i])),
                                      style: TextStyle(
                                          fontSize: AppTokens.fsEyebrow,
                                          fontWeight: FontWeight.w700,
                                          color: c.inkSoft)),
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(_residentName(widget.rows[i]),
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: AppTokens.fsSmall,
                                          fontWeight: FontWeight.w700,
                                          color: c.ink)),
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
                                  style: TextStyle(fontSize: AppTokens.fsSmall, color: c.inkSoft)),
                            )),
                        Expanded(
                          flex: 3,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                            child: ApiStatusChip('${widget.rows[i]['status']}',
                                label: statusLabelOf(widget.rows[i])),
                          ),
                        ),
                        Expanded(
                            flex: 3,
                            child: cell(_shortDate('${widget.rows[i]['updated_at'] ?? ''}'))),
                        SizedBox(
                          width: 40,
                          child: Icon(Icons.chevron_right, color: c.muted, size: 20),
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
    final c = AppColors.of(context);
    return Expanded(
      flex: flex,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        child: Text(text.toUpperCase(),
            style: TextStyle(
                fontSize: AppTokens.fsEyebrow, color: c.thFg, letterSpacing: 0.56, fontWeight: FontWeight.w700)),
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
    final c = AppColors.of(context);
    final sub = subtitle;
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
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
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.border)),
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
                              style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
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
