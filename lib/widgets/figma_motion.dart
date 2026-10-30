// Figma v2 motion kit — orbits, float, pulse, success-pop/ring, toast-in,
// grow-in, shimmer. Mirrors index.css @keyframes with flutter_animate.
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import 'common.dart';

/// Hero visual: two orbit rings + back/front documents + pulsing check.
/// .hero-visual 105x108, .orbit-one inset 4 (8s), .orbit-two 68x68 (6s rev),
/// .hero-document 52x65 r15, .hero-check 31px accent + pulse-soft 2s.
class HeroVisual extends StatefulWidget {
  const HeroVisual({super.key, this.height = designHeight});

  /// The room the hero card gives the artwork.
  ///
  /// The artwork is a fixed [designWidth] x [designHeight] block, but the
  /// card's height is a *type* budget — it shrinks with small text and with
  /// short viewports. When the budget is shorter than the artwork the card's
  /// ClipRRect would slice the top off it, so the block is scaled down as a
  /// whole instead of being re-laid-out. At or above [designHeight] it draws
  /// at natural size.
  final double height;

  /// Everything inside the artwork is positioned against these numbers, so
  /// they are also the aspect ratio the scale preserves.
  static const double designWidth = 105;
  static const double designHeight = 108;

  @override
  State<HeroVisual> createState() => _HeroVisualState();
}

class _HeroVisualState extends State<HeroVisual> with SingleTickerProviderStateMixin {
  late final AnimationController _orbit;
  @override
  void initState() {
    super.initState();
    _orbit = AnimationController(vsync: this, duration: const Duration(seconds: 8))..repeat();
  }

  @override
  void dispose() {
    _orbit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = (widget.height / HeroVisual.designHeight).clamp(0.0, 1.0);
    return SizedBox(
      width: HeroVisual.designWidth * scale,
      height: HeroVisual.designHeight * scale,
      // The design box is laid out at its full 105x108 and then scaled as one
      // piece. Every offset inside it is absolute, so laying it out smaller
      // would move the parts relative to each other; letting it overflow just
      // gets the top sliced off by the card's ClipRRect.
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          key: const ValueKey('hero-art'),
          width: HeroVisual.designWidth,
          height: HeroVisual.designHeight,
          child: _artwork(context),
        ),
      ),
    );
  }

  Widget _artwork(BuildContext context) {
    final c = AppColors.of(context);
    return Stack(
      children: [
        // orbit one — 100x100 SQUARE ring, centered (hero is 105x108).
        // Must be square: BoxShape.circle on a non-square box paints a
        // true circle from the shortest side, which would sit 1.5px away
        // from where the dot orbits and leave a permanent little gap.
        Positioned(
          left: 2.5,
          top: 4,
          child: AnimatedBuilder(
            animation: _orbit,
            builder: (_, child) => Transform.rotate(
              angle: _orbit.value * 2 * math.pi,
              child: child,
            ),
            child: SizedBox(
              width: 100,
              height: 100,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                      ),
                    ),
                  ),
                  // 7px dot, -3 offset: center at exactly +0.5, the middle
                  // of the 1px stroke. The line cuts through the dot.
                  const Positioned(
                    top: -3,
                    left: 0,
                    right: 0,
                    child: Center(child: _OrbitDot()),
                  ),
                ],
              ),
            ),
          ),
        ),
        // orbit two — 68px accent ring, reverse 6s
        Positioned(
          left: 18.5,
          top: 20,
          child: AnimatedBuilder(
            animation: _orbit,
            builder: (_, child) => Transform.rotate(
              angle: -_orbit.value * 2 * math.pi * (8 / 6),
              child: child,
            ),
            child: SizedBox(
              width: 68,
              height: 68,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: c.accent.withValues(alpha: 0.45)),
                      ),
                    ),
                  ),
                  // Dot straddles the 1px stroke: center sits exactly on the ring edge.
                  const Positioned(
                    bottom: -3,
                    left: 0,
                    right: 0,
                    child: Center(child: _OrbitDot(accent: true)),
                  ),
                ],
              ),
            ),
          ),
        ),
        // back document — rotate -12deg
        Positioned(
          left: 15,
          top: 24,
          child: Transform.rotate(
            angle: -12 * math.pi / 180,
            child: Container(
              width: 52,
              height: 65,
              decoration: BoxDecoration(
                color: c.docBackBg,
                borderRadius: BorderRadius.circular(15),
                boxShadow: const [
                  BoxShadow(color: Color(0x4D0A0A23), blurRadius: 24, offset: Offset(0, 15), spreadRadius: -12),
                ],
              ),
              child: Icon(Icons.description, color: c.docBackFg, size: 26),
            ),
          ),
        ),
        // front document — float 3.6s
        Positioned(
          right: 12,
          top: 17,
          child: Transform.rotate(
            angle: 8 * math.pi / 180,
            child: Container(
              key: const ValueKey('hero-doc-front'),
              width: 52,
              height: 65,
              decoration: BoxDecoration(
                color: c.docFrontBg,
                borderRadius: BorderRadius.circular(15),
                boxShadow: const [
                  BoxShadow(color: Color(0x4D0A0A23), blurRadius: 24, offset: Offset(0, 15), spreadRadius: -12),
                ],
              ),
              // The sheet follows the theme (white in light, deep indigo in
              // dark), so the glyph has to as well: the light-mode brand
              // purple would vanish on the dark sheet, and the dark-mode
              // `primary` (a light lavender) would glare on the white one.
              child: Icon(Icons.verified, color: c.docFrontFg, size: 26),
            )
                .animate(onPlay: (c) => c.repeat(reverse: true))
                .moveY(begin: 0, end: -6, duration: 1800.ms, curve: Curves.easeInOut),
          ),
        ),
        // check badge — pulse-soft 2s
        //
        // This badge lives ON the brand gradient, not on a surface, so it
        // keeps the fixed brand orange instead of a palette role: the
        // "fill" orange (#C2410C) is the one meant for white text on a
        // light surface, and it read as a burnt red here. Only the ring
        // follows the theme, because it has to match the gradient behind.
        Positioned(
          right: 1,
          bottom: 8,
          child: Container(
            width: 31,
            height: 31,
            decoration: BoxDecoration(
              color: AppTokens.accent,
              shape: BoxShape.circle,
              border: Border.all(color: c.welcomeTo, width: 4),
            ),
            child: const Icon(Icons.check, color: Colors.white, size: 16),
          )
              .animate(onPlay: (c) => c.repeat(reverse: true))
              .scale(begin: const Offset(1, 1), end: const Offset(1.09, 1.09), duration: 1000.ms, curve: Curves.easeInOut),
        ),
      ],
    );
  }
}

class _OrbitDot extends StatelessWidget {
  const _OrbitDot({this.accent = false});
  final bool accent;
  @override
  Widget build(BuildContext context) {
    // 7px dot with a -3 offset: spans [-3, +4], so its center lands at
    // exactly +0.5 — the center of the 1px inside-aligned ring stroke.
    // The line visibly cuts through the dot's middle.
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(
        // The ring is brand-coloured in both modes, so the neutral dot
        // stays on-brand white rather than following the surface.
        color: accent ? AppColors.of(context).accent : Colors.white,
        shape: BoxShape.circle,
      ),
    );
  }
}

/// Success check — 78x78 green r27 rotate -3deg + expanding rings.
/// success-pop .65s + success-ring 2.4s infinite.
class SuccessCheck extends StatelessWidget {
  const SuccessCheck({super.key});
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return SizedBox(
      width: 100,
      height: 100,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // rings
          Container(
            width: 98,
            height: 98,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: c.green.withValues(alpha: 0.18)),
            ),
          )
              .animate(onPlay: (c) => c.repeat())
              .scale(begin: const Offset(0.8, 0.8), end: const Offset(1.18, 1.18), duration: 2400.ms, curve: Curves.easeOut)
              .fadeOut(duration: 2400.ms),
          Container(
            width: 116,
            height: 116,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(36),
              border: Border.all(color: c.green.withValues(alpha: 0.18)),
            ),
          )
              .animate(onPlay: (c) => c.repeat(), delay: 500.ms)
              .scale(begin: const Offset(0.8, 0.8), end: const Offset(1.18, 1.18), duration: 2400.ms, curve: Curves.easeOut)
              .fadeOut(duration: 2400.ms),
          Transform.rotate(
            angle: -3 * math.pi / 180,
            child: Container(
              width: 78,
              height: 78,
              decoration: BoxDecoration(
                color: c.greenFill,
                borderRadius: BorderRadius.circular(27),
                boxShadow: [
                  BoxShadow(
                    color: c.greenFill.withValues(alpha: 0.65),
                    blurRadius: 35,
                    offset: const Offset(0, 20),
                    spreadRadius: -18,
                  ),
                ],
              ),
              child: Icon(Icons.check, color: c.onBrand, size: 42),
            ),
          )
              .animate()
              .scale(begin: const Offset(0.55, 0.55), end: const Offset(1, 1), duration: 650.ms, curve: AppTokens.ease)
              .fadeIn(duration: 300.ms),
        ],
      ),
    );
  }
}

/// Step line — segments h5 r10; completed + current steps in accent.
///
/// The accent fill grows across a segment instead of popping in: each
/// segment's colour is a fraction (0–1) driven by a [TweenAnimationBuilder],
/// so advancing a step fills the new segment left-to-right and stepping back
/// drains it the same way.
class StepLine extends StatelessWidget {
  const StepLine({super.key, this.active = 0, this.count = 3});
  final int active;
  final int count;
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (int i = 0; i < count; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i == count - 1 ? 0 : 6),
              child: _StepSegment(filled: i <= active),
            ),
          ),
      ],
    );
  }
}

class _StepSegment extends StatelessWidget {
  const _StepSegment({required this.filled});
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return TweenAnimationBuilder<double>(
      // Rebuilds keep the current value as the start, so only the segment
      // that just changed animates — completed ones stay filled.
      tween: Tween<double>(begin: 0, end: filled ? 1 : 0),
      duration: const Duration(milliseconds: 450),
      curve: AppTokens.ease,
      builder: (context, value, _) => Container(
        height: 5,
        decoration: BoxDecoration(
          color: c.border,
          borderRadius: BorderRadius.circular(10),
        ),
        child: FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: value,
          child: Container(
            decoration: BoxDecoration(
              color: c.accent,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ),
    );
  }
}

/// Toast — fixed top-right, toast-in .4s.
class FigmaToast extends StatelessWidget {
  const FigmaToast({super.key, required this.message, this.onClose});
  final String message;
  final VoidCallback? onClose;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      decoration: BoxDecoration(
        color: c.greenSoft,
        borderRadius: BorderRadius.circular(16),
        boxShadow: AppTokens.shadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle, color: c.green, size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Text(message,
                style: TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.green)),
          ),
          if (onClose != null) ...[
            const SizedBox(width: 10),
            GestureDetector(
              onTap: onClose,
              // 16px glyph is far too small to dismiss reliably — pad the
              // tap area to ~44px.
              behavior: HitTestBehavior.opaque,
              child: Semantics(
                button: true,
                label: 'Dismiss',
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Icon(Icons.close, size: 16, color: c.green),
                ),
              ),
            ),
          ],
        ],
      ),
    )
        .animate()
        .fadeIn(duration: 400.ms, curve: AppTokens.ease)
        .moveY(begin: -10, end: 0, duration: 400.ms, curve: AppTokens.ease)
        .scale(begin: const Offset(0.96, 0.96), end: const Offset(1, 1), duration: 400.ms, curve: AppTokens.ease);
  }
}

/// Shimmer loading card — modern skeleton while API loads.
///
/// Wrapped in [DelayedLoading] so a sub-300ms fetch never flashes a skeleton
/// (see the 3-state loading strategy in [DelayedLoading]).
class ShimmerCard extends StatelessWidget {
  const ShimmerCard({super.key, this.height = 90, this.radius = 20});
  final double height;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return DelayedLoading(
      child: Container(
        height: height,
        decoration: BoxDecoration(
            color: c.chipBg,
            borderRadius: BorderRadius.circular(radius)),
      )
          .animate(onPlay: (c) => c.repeat(reverse: true))
          .shimmer(duration: 1400.ms, color: c.surface.withValues(alpha: 0.55)),
    );
  }
}

/// Animated progress bar — .progress i with width transition.
class FigmaProgress extends StatelessWidget {
  const FigmaProgress({super.key, required this.value, this.color});
  final double value;

  /// Null means "brand" — resolved per brightness in build, since a
  /// const default can't read the palette.
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      height: 7,
      decoration: BoxDecoration(color: c.progressBg, borderRadius: BorderRadius.circular(99)),
      child: LayoutBuilder(
        builder: (context, c) {
          return Align(
            alignment: Alignment.centerLeft,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 800),
              curve: AppTokens.ease,
              width: c.maxWidth * value.clamp(0.0, 1.0),
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(99)),
            ),
          );
        },
      ),
    );
  }
}
