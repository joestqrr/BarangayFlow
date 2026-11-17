// Shared widgets — exact Figma v2 copy (src/App.tsx + index.css).
// Buttons, fields, logo, persona switch, entrances + press micro-animations.
import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../api/api_client.dart';
import '../api/fetch_cache.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';

/// Parse a backend timestamp into true local wall-clock time.
///
/// The backend (SQLite) returns naive UTC stamps — `2026-10-21T20:02:11` with
/// no offset marker. Dart's default parser would read those values as *local*,
/// shifting everything by the device's UTC offset (an 8 AM submission shows as
/// "yesterday, 8 PM" in UTC+8, for example). Stamps that already carry a
/// zone ('Z' or +hh:mm) are parsed normally.
DateTime? parseServerStamp(String iso) {
  if (iso.isEmpty) return null;
  final d = DateTime.tryParse(iso);
  if (d == null) return null;
  final hasZone = iso.endsWith('Z') || RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(iso);
  if (hasZone) return d;
  return DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second, d.millisecond, d.microsecond)
      .toLocal();
}

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.light = false});
  final String text;
  final bool light;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Text(
      text.toUpperCase(),
      style: TextStyle(
        color: light ? AppTokens.welcomeEyebrow : c.primary,
        fontSize: AppTokens.fsSmall,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
        height: 1.2,
      ),
    );
  }
}

/// "Which barangay am I acting in?" — a small, non-interactive pill.
///
/// Every signed-in account works inside exactly one barangay, and a
/// mis-scoped action (processing the wrong queue, filing a request in the
/// wrong place) is the expensive mistake. A platform `super_admin` has no
/// barangay at all, so the badge says "All barangays" instead of vanishing.
class BarangayBadge extends StatelessWidget {
  const BarangayBadge({super.key, this.name, this.dense = false});

  /// The signed-in account's barangay; null or blank means the platform.
  final String? name;

  /// Tighter padding and type, for a header that already has a lot to fit.
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final raw = (name ?? '').trim();
    final label = raw.isEmpty ? 'All barangays' : raw;
    return Semantics(
      container: true,
      label: 'Barangay: $label',
      child: Container(
        constraints: const BoxConstraints(maxWidth: 220),
        padding: EdgeInsets.symmetric(
          horizontal: dense ? 9 : 11,
          vertical: dense ? 5 : 6,
        ),
        decoration: BoxDecoration(
          color: c.primarySoft,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              raw.isEmpty ? Icons.public : Icons.location_on_outlined,
              size: dense ? 13 : 14,
              color: c.primaryDark,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppTokens.fsSmall,
                  fontWeight: FontWeight.w700,
                  color: c.primaryDark,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Press-scale wrapper: active scale .94–.98 on tap.
/// Hover never moves the widget (shifting the hit area under the cursor
/// causes enter/exit flicker) — hover feedback is color-only per widget.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.onTap, this.scale = 0.96, this.lift = true});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool lift;
  @override
  State<Pressable> createState() => _PressableState();
}

/// Press-scale timing helper.
///
/// A quick tap flips the pressed flag true and false within ~50 ms, so the
/// scale-down animation (140 ms+) never visibly starts — the pulse looks
/// "missing" on device. This holds the pressed frame for a minimum beat
/// before releasing, and cancels a pending release if a new press begins.
mixin QuickTapPulse<T extends StatefulWidget> on State<T> {
  DateTime _pressStart = DateTime(0);
  Timer? _releaseTimer;

  /// Record the press starting; drop any pending release so a second tap
  /// can never inherit the first tap's hold.
  void pressBegins() {
    _releaseTimer?.cancel();
    _releaseTimer = null;
    _pressStart = DateTime.now();
    // Light click on every pressable so taps feel acknowledged on phones
    // (no-op on platforms without haptics support).
    HapticFeedback.selectionClick();
  }

  /// Release the pressed state, never sooner than [minPress] after the press
  /// began — short taps still get to show the scale-down before springing back.
  void pressEnds(void Function() setReleased, {Duration minPress = const Duration(milliseconds: 140)}) {
    final held = DateTime.now().difference(_pressStart);
    if (held >= minPress) {
      setReleased();
      return;
    }
    _releaseTimer?.cancel();
    _releaseTimer = Timer(minPress - held, () {
      if (mounted) setReleased();
    });
  }

  @override
  void dispose() {
    _releaseTimer?.cancel();
    super.dispose();
  }
}

class _PressableState extends State<Pressable> with QuickTapPulse {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        // Opaque so the whole pressable box is tappable, not just the painted
        // glyphs inside it (a row's empty middle is still the row).
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => setState(() {
          pressBegins();
          _down = true;
        }),
        onTapUp: (_) => pressEnds(() => setState(() => _down = false)),
        onTapCancel: () => pressEnds(() => setState(() => _down = false)),
        child: AnimatedContainer(
          duration: AppTokens.pressDur,
          curve: AppTokens.ease,
          transform: Matrix4.identity()..scale(_down ? widget.scale : 1.0),
          child: widget.child,
        ),
      ),
    );
  }
}

class FlowButton extends StatefulWidget {
  const FlowButton({
    super.key,
    required this.label,
    this.icon,
    this.trailingIcon,
    this.onTap,
    this.secondary = false,
    this.ghost = false,
    this.danger = false,
    this.full = false,
  });
  final String label;
  final IconData? icon;
  final IconData? trailingIcon;
  final VoidCallback? onTap;
  final bool secondary;
  final bool ghost;
  final bool danger;
  final bool full;

  @override
  State<FlowButton> createState() => _FlowButtonState();
}

class _FlowButtonState extends State<FlowButton> with QuickTapPulse {
  bool _hover = false;
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    Color bg;
    Color fg;
    BorderSide? side;
    List<BoxShadow>? shadow;
    if (widget.ghost) {
      bg = Colors.transparent;
      fg = c.primary;
      shadow = null;
    } else if (widget.danger) {
      bg = c.redSoft;
      fg = c.red;
      shadow = null;
    } else if (widget.secondary) {
      bg = c.surface;
      fg = c.iconBtnFg;
      side = BorderSide(color: c.border);
      shadow = AppTokens.shadowSm;
    } else {
      // Hover dims the fill in both modes. Dark mode cannot lighten it:
      // the label is white, and 14% toward white already costs the pair
      // two thirds of its contrast (6.4:1 -> 2.2:1). 18% toward black
      // still separates the button from the near-black canvas.
      bg = !_hover
          ? c.primaryFill
          : c.brightness == Brightness.dark
              ? Color.lerp(c.primaryFill, Colors.black, 0.18)!
              : AppTokens.primaryDark;
      fg = c.onBrand;
      shadow = [
        BoxShadow(
          color: c.primaryFill.withValues(alpha: _hover ? 0.9 : 0.85),
          blurRadius: _hover ? 26 : 22,
          offset: const Offset(0, 12),
          spreadRadius: -12,
        ),
      ];
    }

    final btn = MouseRegion(
      cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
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
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 280),
          curve: AppTokens.ease,
          transform: Matrix4.identity()..scale(_down ? 0.96 : 1.0),
          // 44 is the touch floor, not a look: the 42px this used to be was
          // under it on every primary action in the app.
          constraints: const BoxConstraints(minHeight: AppTokens.minTapTarget),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppTokens.radiusBtn),
            border: side != null ? Border.fromBorderSide(side) : null,
            boxShadow: shadow,
          ),
          child: Row(
            mainAxisSize: widget.full ? MainAxisSize.max : MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 18, color: fg),
                const SizedBox(width: 7),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: AppTokens.fsSmall,
                    fontWeight: FontWeight.w800,
                    color: fg,
                    height: 1.2,
                  ),
                ),
              ),
              if (widget.trailingIcon != null) ...[
                const SizedBox(width: 7),
                Icon(widget.trailingIcon, size: 18, color: fg),
              ],
            ],
          ),
        ),
      ),
    );
    if (widget.full) return SizedBox(width: double.infinity, child: btn);
    return btn;
  }
}

class FlowField extends StatelessWidget {
  const FlowField({super.key, required this.label, this.hint, this.multiline = false, this.initial});
  final String label;
  final String? hint;
  final bool multiline;
  final String? initial;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.inkSoft),
        ),
        const SizedBox(height: 7),
        TextFormField(
          initialValue: initial,
          maxLines: multiline ? 4 : 1,
          style: TextStyle(fontSize: AppTokens.fsSmall, color: c.ink),
          decoration: InputDecoration(hintText: hint),
        ),
      ],
    );
  }
}

/// Search field — `.search-field`: h42, bg fieldBg, radius 15, focus white.
///
/// Carries its own clear (✕) button whenever there is text, because every
/// caller applies the query on submit: without it, a search that matched
/// nothing could only be undone by pressing Enter on an empty box — the exact
/// dead end a filtered list otherwise leaves the resident in.
class FigmaSearchField extends StatefulWidget {
  const FigmaSearchField({
    super.key,
    this.controller,
    this.hint = 'Search',
    this.onSubmitted,
    this.onChanged,
    this.minWidth = 260,
  });
  final TextEditingController? controller;
  final String hint;
  final ValueChanged<String>? onSubmitted;

  /// Fires on every keystroke. Callers use it to drop an applied query the
  /// moment the box is emptied by backspacing, not just via the ✕ button.
  final ValueChanged<String>? onChanged;
  final double minWidth;
  @override
  State<FigmaSearchField> createState() => _FigmaSearchFieldState();
}

class _FigmaSearchFieldState extends State<FigmaSearchField> {
  bool _focus = false;

  @override
  void initState() {
    super.initState();
    // The ✕ button's visibility follows the text, and the controller is owned
    // by the caller, so the field listens to it rather than tracking a copy.
    widget.controller?.addListener(_onText);
  }

  @override
  void didUpdateWidget(FigmaSearchField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?.removeListener(_onText);
      widget.controller?.addListener(_onText);
    }
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onText);
    super.dispose();
  }

  void _onText() {
    if (mounted) setState(() {});
  }

  /// Empty the box and tell the caller to drop the search it applied.
  void _clear() {
    widget.controller?.clear();
    widget.onChanged?.call('');
    widget.onSubmitted?.call('');
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return FocusScope(
      child: Focus(
        onFocusChange: (v) => setState(() => _focus = v),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: AppTokens.ease,
          constraints: BoxConstraints(minWidth: widget.minWidth),
          // The ✕ inside is only a real target if the field can hold one: 46
          // = the 44px target plus the 1px border on each side (Container
          // subtracts the border from the content box). The prototyped 42
          // gave the ✕ a 42×42 hit area, under the touch floor.
          height: AppTokens.minTapTarget + 2,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            color: _focus ? c.surface : c.fieldBg,
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: _focus ? c.focusRingSoft : Colors.transparent,
            ),
            boxShadow: _focus
                ? [
                    BoxShadow(
                      color: c.primarySoft,
                      blurRadius: 0,
                      spreadRadius: 4,
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Icon(Icons.search, size: 20, color: c.muted),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: widget.controller,
                  onSubmitted: widget.onSubmitted,
                  onChanged: widget.onChanged,
                  textInputAction: TextInputAction.search,
                  style: TextStyle(fontSize: AppTokens.fsSmall, color: c.ink),
                  decoration: InputDecoration(
                    hintText: widget.hint,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    hintStyle: TextStyle(
                        fontSize: AppTokens.fsSmall,
                        color: c.muted),
                  ),
                ),
              ),
              if ((widget.controller?.text ?? '').isNotEmpty)
                GestureDetector(
                  onTap: _clear,
                  behavior: HitTestBehavior.opaque,
                  child: Semantics(
                    button: true,
                    label: 'Clear search',
                    child: SizedBox(
                      // 44×44 inside the field: a real target rather than the
                      // 18px glyph it draws.
                      width: AppTokens.minTapTarget,
                      height: AppTokens.minTapTarget,
                      child: Center(
                        child: Icon(Icons.close, size: 18, color: c.muted),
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

class FlowLogoMark extends StatelessWidget {
  /// The official BarangayFlow brand mark, drawn straight from
  /// assets/branding/barangayflow_logo_markWHITE.svg — a -4° rotated tile in
  /// the indigo gradient (#4F46E5 → #3B33B8) carrying the white barangay hall
  /// (roof gable + three pillars) over the flow wave.
  ///
  /// Rendering the SVG itself keeps every surface (resident home, auth
  /// screens, staff sidebar, splash fallback) in sync with the one brand file.
  const FlowLogoMark({super.key, this.size = 34, this.shadow = false});
  static const String asset =
      'assets/branding/barangayflow_logo_markWHITE.svg';

  /// The tile's drop shadow, sampled from the brand file's own gradient end
  /// stop (#3B33B8) — brand artwork ink, not a UI palette role, so it does not
  /// live in [AppColors] and does not change with the theme. The mark itself is
  /// the SVG, colours and all.
  static const _tileShadow = Color(0xFF3B33B8);
  final double size;
  final bool shadow;
  @override
  Widget build(BuildContext context) {
    final mark = SvgPicture.asset(
      asset,
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
    if (!shadow) return mark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        // The tile spans 96 of the 104-unit viewBox.
        borderRadius: BorderRadius.circular(size * 34 / 104),
        boxShadow: [
          BoxShadow(
            color: _tileShadow.withValues(alpha: 0.55),
            blurRadius: 18,
            offset: const Offset(0, 8),
            spreadRadius: -8,
          ),
        ],
      ),
      child: mark,
    );
  }
}

class FlowLogo extends StatelessWidget {
  const FlowLogo({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const FlowLogoMark(size: 34, shadow: true),
        if (!compact) ...[
          const SizedBox(width: 9),
          Flexible(
            child: Text(
              'BarangayFlow',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: c.primaryDark,
                letterSpacing: -0.6,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class PersonaSwitch extends StatelessWidget {
  const PersonaSwitch({super.key, required this.persona, required this.onChange});
  final String persona;
  final ValueChanged<String> onChange;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    Widget tab(String key, IconData icon, String label) {
      final active = persona == key;
      return GestureDetector(
        onTap: () => onChange(key),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: AppTokens.ease,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: active ? c.primaryFill : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: c.primaryFill.withValues(alpha: 0.7),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                      spreadRadius: -8,
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: active ? c.onBrand : c.muted),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: AppTokens.fsSmall,
                  fontWeight: FontWeight.w700,
                  color: active ? c.onBrand : c.muted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: c.surface.withValues(alpha: 0.86),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: c.border.withValues(alpha: 0.9)),
            boxShadow: AppTokens.shadow,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              tab('resident', Icons.smartphone, 'Resident'),
              const SizedBox(width: 4),
              tab('staff', Icons.space_dashboard, 'Staff'),
            ],
          ),
        ),
      ),
    );
  }
}

/// Page entrance — CSS `page-in .45s var(--ease) both`.
class SoftRise extends StatelessWidget {
  const SoftRise({super.key, required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;
  @override
  Widget build(BuildContext context) {
    return child
        .animate()
        .fadeIn(duration: 450.ms, delay: delay, curve: Curves.easeOutCubic)
        .moveY(begin: 12, end: 0, duration: 450.ms, delay: delay, curve: const Cubic(0.16, 1, 0.3, 1));
  }
}

/// Throttles a loading placeholder (skeleton screen or spinner) so a fast
/// fetch never flashes it — the 3-state loading strategy:
///
/// * fetch < 300ms  → the placeholder is never revealed; content just appears,
///   so the transition feels instant.
/// * 300ms – 1s     → the placeholder fades in smoothly once [delay] elapses.
/// * > 1s           → the placeholder stays until the data arrives.
///
/// The [child] is kept mounted (just transparent) during the delay so the
/// placeholder's space is reserved — there's no layout jump when it fades in.
class DelayedLoading extends StatefulWidget {
  const DelayedLoading({
    super.key,
    required this.child,
    this.delay = const Duration(milliseconds: 320),
    this.fade = const Duration(milliseconds: 260),
  });

  /// The skeleton / spinner to reveal after [delay].
  final Widget child;

  /// How long a load must take before the placeholder is shown at all.
  final Duration delay;

  /// How long the placeholder takes to fade in once revealed.
  final Duration fade;

  @override
  State<DelayedLoading> createState() => _DelayedLoadingState();
}

class _DelayedLoadingState extends State<DelayedLoading> {
  bool _visible = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: widget.fade,
      curve: Curves.easeOut,
      child: widget.child,
    );
  }
}

/// Staggered entrance for lists — each child rises with +60ms delay.
class StaggerColumn extends StatelessWidget {
  const StaggerColumn({super.key, required this.children, this.step = const Duration(milliseconds: 60)});
  final List<Widget> children;
  final Duration step;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < children.length; i++)
          SoftRise(delay: step * i, child: children[i]),
      ],
    );
  }
}

/// Section heading — `.section-heading`.
class SectionHeading extends StatelessWidget {
  const SectionHeading({super.key, required this.title, this.subtitle, this.action});
  final String title;
  final String? subtitle;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 13),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.32, height: 1.35)),
                if (subtitle != null)
                  Text(subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted, height: 1.5)),
              ],
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

class FigmaTextButton extends StatelessWidget {
  const FigmaTextButton({super.key, required this.label, this.onTap});
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return GestureDetector(
      onTap: onTap,
      // Text links are still pressables — hold the hit area at the 44px touch
      // floor and make the whole box tappable, not just the glyphs. (The
      // padding alone landed at 42–43.)
      behavior: HitTestBehavior.opaque,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppTokens.minTapTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(label,
                style: TextStyle(
                    fontSize: AppTokens.fsSmall,
                    fontWeight: FontWeight.w700,
                    color: c.primary)),
          ),
        ),
      ),
    );
  }
}

/// Poll interval for header bell dots — one tiny `unread_count` read.
const _unreadPollEvery = Duration(seconds: 5);

/// Poll interval for data screens that must track server-side changes
/// while they're open — staff approving a request, a notification landing
/// on the resident's device.
const liveRefreshEvery = Duration(seconds: 8);

/// Live unread-dot state for screens that own a header bell
/// (resident home + My Requests, staff shell).
///
/// Mix in, expose [unreadApi], call [startUnreadPoll] in `initState` and
/// [stopUnreadPoll] in `dispose`, then pass [hasUnread] to the header.
/// The dot refreshes on three triggers: initial load (cache-shared with the
/// notifications screen), a 5s poll, and app resume from background.
mixin UnreadDot<T extends StatefulWidget> on State<T> {
  /// Client used for the unread-count read.
  ApiClient get unreadApi;

  /// Current dot state for the header's `hasUnread`.
  bool hasUnread = false;

  Timer? _unreadTimer;
  late final _UnreadResumeHook _resumeHook =
      _UnreadResumeHook(_refreshBusted);

  void startUnreadPoll() {
    refreshUnread();
    _unreadTimer?.cancel();
    _unreadTimer =
        Timer.periodic(_unreadPollEvery, (_) => _refreshBusted());
    WidgetsBinding.instance.addObserver(_resumeHook);
  }

  void stopUnreadPoll() {
    _unreadTimer?.cancel();
    _unreadTimer = null;
    WidgetsBinding.instance.removeObserver(_resumeHook);
  }

  /// Reloads the dot. Poll/resume bust the cache first so the read hits the
  /// server; the initial load reuses the shared cached response.
  /// Rebuilds only when the value actually changed.
  Future<void> refreshUnread({bool bust = false}) async {
    try {
      if (bust) invalidateApiCache('/api/notifications');
      final res = await fetch('/api/notifications',
              () => unreadApi.get('/api/notifications'))
          as Map<String, dynamic>;
      final data = Map<String, dynamic>.from(res['data'] as Map);
      final next = (data['unread_count'] as int? ?? 0) > 0;
      if (!mounted || next == hasUnread) return;
      setState(() => hasUnread = next);
    } catch (_) {
      // No dot on error — a notif failure must never break the screen.
    }
  }

  Future<void> _refreshBusted() => refreshUnread(bust: true);
}

/// Forwards app-resume to the owning [UnreadDot] state.
class _UnreadResumeHook with WidgetsBindingObserver {
  _UnreadResumeHook(this.onResume);
  final Future<void> Function() onResume;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) onResume();
  }
}

/// Mix in to keep a data screen in step with the server without the user
/// reopening the app.
///
/// Staff and the resident run as separate app instances (often separate
/// devices), and the transport is one-shot REST — nothing is pushed when a
/// staff approval lands, and `fetch` parks every response as a future that
/// outlives the change. So the resident screen has to ask: this busts
/// [livePrefixes] on a timer and on app resume, then calls [onLiveRefresh]
/// to reload. Busting first is what makes the reload hit the server rather
/// than re-hand back the stale future [fetch] cached.
///
/// Mix in next to [UnreadDot] (they poll different resources, no shared
/// state) — implement [livePrefixes] and [onLiveRefresh], call
/// [startLiveRefresh] in `initState` and [stopLiveRefresh] in `dispose`.
///
/// [onLiveRefresh] must reload quietly: fetch behind the current UI and
/// rebuild only when the payload actually changed (compare with
/// [jsonEquals]). A tick that swaps the future in unconditionally flashes
/// the skeleton and replays the rows' entrance animations every few
/// seconds — the poll has to be invisible until something really changed.
mixin LiveRefresh<T extends StatefulWidget> on State<T> {
  /// Cache prefixes this screen's data lives under.
  List<String> get livePrefixes;

  /// Reloads the screen's data; runs after [livePrefixes] is invalidated.
  /// Guard it against mid-action reloads (uploads) where a reload would
  /// discard the optimistic state.
  void onLiveRefresh();

  /// Steady-state poll interval. Screens carry a tiny `unread_count` read
  /// (home, requests) and can leave it at the default; the notifications
  /// inbox is the thing the resident is staring at and overrides it lower.
  Duration get liveInterval => liveRefreshEvery;

  /// Delay before the first busted refresh. The mount load renders from the
  /// cache, so without this a screen can sit on a stale status for a whole
  /// interval after the user navigates back to it.
  Duration get liveFirstDelay => const Duration(seconds: 2);

  Timer? _liveTimer;
  Timer? _liveFirstTimer;
  late final _LiveResumeHook _liveHook = _LiveResumeHook(_liveTick);

  void startLiveRefresh() {
    _liveTimer?.cancel();
    _liveFirstTimer?.cancel();
    _liveFirstTimer = Timer(liveFirstDelay, () {
      _liveTick();
      _liveTimer = Timer.periodic(liveInterval, (_) => _liveTick());
    });
    WidgetsBinding.instance.addObserver(_liveHook);
  }

  void stopLiveRefresh() {
    _liveTimer?.cancel();
    _liveTimer = null;
    _liveFirstTimer?.cancel();
    _liveFirstTimer = null;
    WidgetsBinding.instance.removeObserver(_liveHook);
  }

  void _liveTick() {
    for (final prefix in livePrefixes) {
      invalidateApiCache(prefix);
    }
    if (!mounted) return;
    onLiveRefresh();
  }
}

/// Forwards app-resume to the owning [LiveRefresh] state — same reason as
/// [_UnreadResumeHook]: backgrounding the app stops the timer, and staff
/// keeps approving.
class _LiveResumeHook with WidgetsBindingObserver {
  _LiveResumeHook(this.onResume);
  final VoidCallback onResume;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) onResume();
  }
}

/// Centers auth forms on wide screens so they don't stretch full-width
/// in a desktop browser. Mobile (<640px) keeps the full-bleed layout;
/// desktop gets a max-width card matching the staff sign-in.
///
/// [footer] pins a control — the registration wizard's Back / Next — outside
/// the scroll view. A multi-step form whose only "Next" button sits below the
/// fold asks the user to discover a scroll first; elderly residents often
/// don't, and stop on the first step believing the form ended there.
class ResponsiveAuthCard extends StatelessWidget {
  const ResponsiveAuthCard({
    super.key,
    required this.child,
    this.maxWidth = 440,
    this.footer,
  });
  final Widget child;
  final double maxWidth;
  final Widget? footer;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth > 640;
        final pinned = footer != null;
        if (!wide) {
          final scroll = SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(26, 28, 26, pinned ? 8 : 24),
            child: child,
          );
          if (!pinned) return scroll;
          return Column(
            children: [
              Expanded(child: scroll),
              Container(
                padding: const EdgeInsets.fromLTRB(26, 8, 26, 18),
                decoration: BoxDecoration(
                  color: c.canvas,
                  border: Border(top: BorderSide(color: c.border)),
                ),
                child: footer,
              ),
            ],
          );
        }
        final card = ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: c.border),
              boxShadow: [
                BoxShadow(
                  color: c.primaryDark.withValues(alpha: 0.08),
                  blurRadius: 40,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: !pinned
                ? Padding(padding: const EdgeInsets.all(32), child: child)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(32, 32, 32, 8),
                          child: child,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
                        child: footer,
                      ),
                    ],
                  ),
          ),
        );
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: card,
          ),
        );
      },
    );
  }
}

/// Segmented pill row: one lit segment, press-scale on tap.
///
/// Shared by the resident Settings page and the staff Settings panel so the
/// two controls read as the same widget — only what the index *means*
/// differs (a text-size step vs. a ThemeMode).
class SegmentedControl extends StatelessWidget {
  const SegmentedControl({
    super.key,
    required this.labels,
    required this.selected,
    this.onSelect,
    this.onSelectAt,
    required this.semanticsPrefix,
  }) : assert(onSelect != null || onSelectAt != null,
            'SegmentedControl needs onSelect or onSelectAt');

  final List<String> labels;
  final int selected;

  /// Fires with the picked index. Ignored when [onSelectAt] is given.
  final ValueChanged<int>? onSelect;

  /// Like [onSelect], plus the picked segment's centre in global (window)
  /// coordinates — the seed point for the appearance wipe. A tap near a
  /// pill's edge would start the wave lopsided, so the pill's centre is used
  /// rather than the finger.
  final void Function(int index, Offset globalOrigin)? onSelectAt;

  final String semanticsPrefix;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.fieldBg,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      ),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(child: _segment(context, i, c)),
        ],
      ),
    );
  }

  Widget _segment(BuildContext context, int index, AppColors c) {
    final active = selected == index;
    return Builder(
      builder: (segmentContext) => Pressable(
        onTap: () {
          final onSelectAt = this.onSelectAt;
          if (onSelectAt == null) {
            onSelect?.call(index);
            return;
          }
          // The Builder's render object is the whole segment, unaffected by
          // Pressable's press-scale transform on the child below it.
          final box = segmentContext.findRenderObject();
          final origin =
              box is RenderBox ? box.localToGlobal(box.size.center(Offset.zero)) : Offset.zero;
          onSelectAt(index, origin);
        },
        child: Semantics(
          button: true,
          selected: active,
          // "Large text size, selected" — the pill alone reads as a stray
          // word to a screen reader.
          label: '${labels[index]} $semanticsPrefix',
          child: AnimatedContainer(
            duration: AppTokens.pressDur,
            curve: AppTokens.ease,
            // 40px: the pill row is a secondary control, but still clears
            // the comfortable-target floor once the 4px inset is counted.
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? c.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: active
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(
                            alpha: c.brightness == Brightness.dark ? 0.32 : 0.07),
                        blurRadius: 6,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              labels[index],
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: AppTokens.fsMeta,
                fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                color: active ? c.ink : c.muted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
