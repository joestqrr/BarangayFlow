// Resident page scaffold + headers + bottom nav.
// NOTE: The old Figma demo phone frame (390x800, 7px border, notch,
// shadow) was removed — the app now renders full-screen on every
// device (phone, desktop, web). No fake device bezel anywhere.
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import 'common.dart';

class PhoneShell extends StatelessWidget {
  const PhoneShell({super.key, required this.child, this.bottomNav});
  final Widget child;
  final Widget? bottomNav;

  @override
  Widget build(BuildContext context) {
    // Full-screen on phones; on tablets/desktop/web the column is centered
    // and capped at a comfortable reading width so the mobile UI never
    // stretches edge-to-edge across a wide window.
    // Top inset is handled inside MobileHeader itself (so its blurred
    // background extends behind the status bar instead of leaving a gap).
    // Here we only enforce the bottom inset for the home-indicator /
    // navigation bar to avoid double status-bar padding.
    return Scaffold(
      backgroundColor: AppColors.of(context).canvas,
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Expanded(child: child),
                bottomNav ?? const SizedBox.shrink(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class MobileHeader extends StatelessWidget {
  const MobileHeader({
    super.key,
    this.title,
    this.back = false,
    this.onBack,
    this.onNotifications,
    this.hasUnread = false,
    this.barangay,
  });
  final String? title;
  final bool back;
  final VoidCallback? onBack;
  final VoidCallback? onNotifications;
  /// Drives the orange dot on the bell. It must reflect the real unread
  /// count (passed in by the screen) — never just "bell exists".
  final bool hasUnread;

  /// The account's barangay, shown so a resident always knows which barangay
  /// their account belongs to. The home header gets a pill; titled headers get
  /// a quiet second line under the title (no room for a pill there).
  final String? barangay;
  @override
  Widget build(BuildContext context) {
    // System status-bar inset (clock / battery area). PhoneShell sets
    // SafeArea(top: false) so this header draws edge-to-edge — we paint
    // our blurred bg *behind* the status bar (outer Container) and push
    // the logo / bell *below* it (inner padding). Without this the logo
    // sits under "7:21" and the bell sits under the battery icon.
    final topInset = MediaQuery.paddingOf(context).top;
    final c = AppColors.of(context);
    Widget right() {
      if (onNotifications != null) {
        return Stack(
          clipBehavior: Clip.none,
          children: [
            _IconBtn(
                icon: Icons.notifications_outlined,
                semanticLabel: 'Notifications',
                onTap: onNotifications),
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
                    border: Border.all(color: c.surface, width: 2),
                  ),
                ),
              ),
          ],
        );
      }
      return const SizedBox(width: 44);
    }

    // Home header (no title, no back): logo gets all the room it needs,
    // bell is a fixed 40px slot — nothing is clipped or overlapped.
    if (title == null && !back) {
      return ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: EdgeInsets.only(top: topInset),
            color: c.headerTint,
            child: Container(
              height: 64,
              padding: const EdgeInsets.fromLTRB(19, 10, 19, 8),
              child: Row(
                children: [
                  const FlowLogo(),
                  if (barangay != null) ...[
                    const SizedBox(width: 10),
                    // Expanded, not fixed: the logo keeps its size and a long
                    // barangay name ellipsizes instead of pushing the bell off.
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: BarangayBadge(name: barangay, dense: true),
                      ),
                    ),
                  ] else
                    const Spacer(),
                  right(),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // Detail headers: classic 40 / expanded / 40 app-bar pattern.
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: EdgeInsets.only(top: topInset),
          color: c.headerTint,
          child: Container(
            height: 64,
            padding: const EdgeInsets.fromLTRB(19, 10, 19, 8),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: back
                        ? _IconBtn(
                            icon: Icons.arrow_back,
                            semanticLabel: 'Back',
                            onTap: onBack)
                        : const FlowLogo(compact: true),
                  ),
                ),
                Expanded(
                  child: title == null
                      ? const SizedBox()
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title!,
                              textAlign: TextAlign.center,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: c.ink),
                            ),
                            if (barangay != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: Text(
                                  barangay!,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: AppTokens.fsMeta,
                                    color: c.muted,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                          ],
                        ),
                ),
                SizedBox(
                  width: 44,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: right(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Minimal sub-page header: a single lavender back button, no title bar.
///
/// The request flow opens directly on the document hero, so a titled bar
/// would push the whole page down and break the reference layout. The
/// status-bar inset is added here (same as [MobileHeader]) so the button
/// never sits under the clock or notch.
class FloatingBackHeader extends StatelessWidget {
  const FloatingBackHeader({super.key, required this.onBack});
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final topInset = MediaQuery.paddingOf(context).top;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, topInset + 10, 18, 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: _IconBtn(
          icon: Icons.arrow_back,
          semanticLabel: 'Back',
          onTap: onBack,
          background: c.primarySoft,
          foreground: c.primary,
        ),
      ),
    );
  }
}

class _IconBtn extends StatefulWidget {
  const _IconBtn({
    required this.icon,
    required this.semanticLabel,
    this.onTap,
    this.background,
    this.foreground,
  });
  final IconData icon;

  /// Spoken by screen readers — an icon-only button is invisible to
  /// non-sighted users without it.
  final String semanticLabel;
  final VoidCallback? onTap;
  final Color? background;
  final Color? foreground;
  @override
  State<_IconBtn> createState() => _IconBtnState();
}

class _IconBtnState extends State<_IconBtn> with QuickTapPulse {
  bool _hover = false;
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final bg = widget.background ?? c.iconBtnBg;
    final fg = widget.foreground ?? c.iconBtnFg;
    final restBg = _hover && widget.background == null ? c.primarySoft : bg;
    final restFg = _hover && widget.foreground == null ? c.primary : fg;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        onTapDown: (_) => setState(() {
          pressBegins();
          _down = true;
        }),
        onTapUp: (_) => pressEnds(() => setState(() => _down = false)),
        onTapCancel: () => pressEnds(() => setState(() => _down = false)),
        child: Semantics(
          // One semantic unit: a named button, not a bare 22px glyph.
          button: true,
          label: widget.semanticLabel,
          child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: AppTokens.ease,
          // 44×44 is the smallest comfortable finger target (Apple HIG /
          // Material) — the icon stays 22 so the visual weight is unchanged.
          width: 44,
          height: 44,
          // Press scale only — no hover shift (flickers under cursor).
          transform: Matrix4.identity()..scale(_down ? 0.94 : 1.0),
          decoration: BoxDecoration(
            color: restBg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(widget.icon, size: 22, color: restFg),
          ),
        ),
      ),
    );
  }
}

class ResidentBottomNav extends StatelessWidget {
  const ResidentBottomNav({super.key, required this.active, required this.onNavigate});
  final String active;
  final ValueChanged<String> onNavigate;

  static const _tabKeys = ['home', 'requests', 'profile'];

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final tabIndex = _tabKeys.contains(active) ? _tabKeys.indexOf(active) : 0;

    Widget item(
      int index,
      IconData outlined,
      IconData filled,
      String label,
    ) {
      final isActive = active == _tabKeys[index];
      final Color target =
          // WCAG AA pass: #94A3B8 was 2.56:1 on the white nav bar — below
          // even the 3:1 graphics floor for the 11px labels. c.muted holds
          // 4.76:1 in light and 7.4:1 in dark while still reading as
          // "inactive" next to primary.
          isActive ? c.primary : c.muted;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            // Selection click so tab changes feel acknowledged on phones.
            HapticFeedback.selectionClick();
            onNavigate(_tabKeys[index]);
          },
          behavior: HitTestBehavior.opaque,
          child: Semantics(
            // Spoken as "Home, tab, 1 of 3, selected" rather than bare text.
            button: true,
            selected: isActive,
            child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Icon color lerps instead of snapping on tab change.
              TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: target),
                duration: const Duration(milliseconds: 250),
                curve: AppTokens.ease,
                builder: (_, color, __) => Icon(
                    isActive ? filled : outlined,
                    size: 22,
                    color: color),
              ),
              const SizedBox(height: 3),
              // Label color/weight eases instead of snapping.
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 250),
                curve: AppTokens.ease,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: AppTokens.fsMeta,
                  color: target,
                  fontWeight:
                      isActive ? FontWeight.w800 : FontWeight.w400,
                ),
                child: Text(label),
              ),
              ],
            ),
          ),
        ),
      );
    }

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          height: 72,
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 5),
          color: c.navTint,
          child: ClipRect(
            child: SizedBox(
              width: double.infinity,
              child: LayoutBuilder(builder: (context, cons) {
                // Equal-width tab cells — the highlight pill measures against
                // them, so it always lines up with the active icon.
                final cell = cons.maxWidth / _tabKeys.length;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // The light-blue pill: ONE widget that slides to the
                    // active tab, instead of each tab fading its own pill
                    // — the highlight reads as a single smooth glide.
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 280),
                      curve: AppTokens.ease,
                      left: tabIndex * cell + 2,
                      width: cell - 4,
                      top: 0,
                      bottom: 0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: c.primarySoft,
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        item(0, Icons.home_outlined, Icons.home, 'Home'),
                        item(1, Icons.description_outlined, Icons.description,
                            'My Requests'),
                        item(2, Icons.person_outline, Icons.person, 'Profile'),
                      ],
                    ),
                  ],
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
