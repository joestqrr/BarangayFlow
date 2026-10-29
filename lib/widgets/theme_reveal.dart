// The appearance switch, made visible: the incoming palette blooms out of
// the pill that was tapped, from under a sheet of the outgoing canvas.
//
// Why a wipe instead of a colour fade: [AppColors] hands out two discrete,
// hand-tuned role sets (45 roles each) resolved by brightness, not two
// lerpable ThemeData. A crossfade would have to fade the *old* surfaces out
// while every role underneath jumped, which is exactly the tearing
// MaterialApp's 1ms theme animation avoids. So the palette still snaps on
// one frame — this widget simply hides that frame behind a sheet of the old
// canvas and opens a growing hole in it, so the new theme arrives as a wave
// instead of a flip.
//
// Mounted inside MaterialApp.builder, which is above the Navigator: a switch
// made from a pushed route or under a dialog still wipes the whole screen,
// not just the subtree that owns the control. It only reacts to a *palette*
// change (text-size steps never touch the palette) and only when the switch
// came from a tap, so an OS light/dark flip at sunset lands instantly rather
// than firing a wipe the resident never asked for.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_settings.dart';

/// Full-screen iris reveal for appearance changes. See the file header.
class ThemeReveal extends StatefulWidget {
  const ThemeReveal({super.key, required this.settings, required this.child});

  /// Owns the tap point for the current switch — see
  /// [AppSettings.takeThemeSwitchOrigin].
  final AppSettings settings;

  /// The app itself (the Navigator), painted under the wipe.
  final Widget child;

  @override
  State<ThemeReveal> createState() => _ThemeRevealState();
}

class _ThemeRevealState extends State<ThemeReveal>
    with SingleTickerProviderStateMixin {
  /// Long enough to read as a deliberate sweep, short enough that a resident
  /// flipping through all three options does not have to wait on it.
  static const _duration = Duration(milliseconds: 560);

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: _duration,
  );

  /// Whole-screen coordinates of the wavefront's centre.
  Offset _origin = Offset.zero;

  /// The palette being wiped away, and the one underneath it (the glow at
  /// the wavefront is drawn from the incoming brand colour).
  AppColors _outgoing = AppColors.light;
  AppColors _incoming = AppColors.light;

  /// The palette this widget painted last. A change means the theme actually
  /// flipped; anything else (a text-size step, a rebuild) leaves it alone.
  AppColors? _painted;

  /// True only while the wipe is on screen — an idle app keeps no full-screen
  /// painter in the tree.
  bool _active = false;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_onStatus);
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(() => _active = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final palette = AppColors.of(context);
    final previous = _painted;
    _painted = palette;
    if (previous == null || previous == palette) return;

    // Consumed either way, so a skipped wipe cannot leave the origin behind.
    final origin = widget.settings.takeThemeSwitchOrigin();
    // Reduce-motion, and switches the resident did not initiate, land on the
    // next frame with no transition — an unsolicited full-screen wipe is a
    // flash, not an effect.
    if (origin == null || MediaQuery.disableAnimationsOf(context)) return;

    _outgoing = previous;
    _incoming = palette;
    _origin = origin;
    // No setState: this runs inside the build that already carries the new
    // palette, and the sheet must be up on that very frame. A status flip or
    // a rebuild in between would let one frame of the new theme slip through
    // before the wipe covers it.
    _active = true;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        widget.child,
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              if (!_active) return const SizedBox.shrink();
              return CustomPaint(
                key: const ValueKey('theme-reveal'),
                painter: _RevealPainter(
                  backdrop: _outgoing.canvas,
                  glow: _incoming.primary,
                  origin: _origin,
                  // Quadratic ease-out: most of the sweep happens while the
                  // wavefront is still on screen, then it decelerates off the
                  // far corner instead of racing there and crawling.
                  progress: Curves.easeOutQuad.transform(_controller.value),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _RevealPainter extends CustomPainter {
  const _RevealPainter({
    required this.backdrop,
    required this.glow,
    required this.origin,
    required this.progress,
  });

  /// The outgoing page tone, painted everywhere the new theme has not reached.
  final Color backdrop;

  /// Incoming brand colour for the fringe trailing the wavefront.
  final Color glow;

  final Offset origin;

  /// 0 = fully covered, 1 = fully revealed.
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    // Cover the far corner, not just the viewport edge: a hole that stops at
    // the nearer edge leaves a wedge of the old theme in place.
    final far = math.max(
      math.max(
        (origin - Offset.zero).distance,
        (origin - Offset(size.width, 0)).distance,
      ),
      math.max(
        (origin - Offset(0, size.height)).distance,
        (origin - Offset(size.width, size.height)).distance,
      ),
    );
    final radius = progress * far;

    final sheet = Path()
      ..addRect(Offset.zero & size)
      ..addOval(Rect.fromCircle(center: origin, radius: radius))
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(sheet, Paint()..color = backdrop);

    // Soft edge: three hairlines trailing the hole instead of a blurred ring.
    // A MaskFilter over a screen-sized circle is expensive, and the glow is
    // too faint to be worth that on every frame.
    final fade = (1.0 - progress).clamp(0.0, 1.0);
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        origin,
        radius - 6.0 * i,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 9.0 - 2.4 * i
          ..color = glow.withValues(alpha: (0.20 - 0.05 * i) * fade),
      );
    }
  }

  @override
  bool shouldRepaint(_RevealPainter old) =>
      old.progress != progress ||
      old.origin != origin ||
      old.backdrop != backdrop ||
      old.glow != glow;
}
