// Cold-boot splash: the final full-screen Lottie artwork
// (assets/lottie/barangayflow_splashFINAL WHITE.json), shown full-bleed on
// its own background, retinted to the app shell tone (#FBFAF8). It builds the
// official brand mark over the doc cards and orbit blooms, pops the check
// seal, then dissolves itself out on staggered beats (blooms -> docs/tracker
// -> brand lockup last — see tools/final_outro.py) so the app crossfades in
// over the bare canvas tone with no frozen hold in between (see lib/main.dart).
//
// The composition is 390x844 @60fps and runs 240 frames (4.0s): the authored
// 216-frame cut plus a 24-frame staggered outro. Its duration is
// authoritative and it always plays to the last frame — no recolour, no trim.
//
// Timing rules:
//  * it hands off once the artwork has played to its last frame — the outro
//    ends with only the bare canvas tone on screen, so the app fades in
//    with no artwork content under it — AND once the saved session is
//    restored;
//  * [minDuration] only prevents a one-frame flash if the asset is missing;
//  * [maxDuration] is a safety net for a broken file, not the intended
//    length — the artwork's own duration wins.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

import '../theme/app_tokens.dart';
import '../widgets/common.dart' show FlowLogoMark;
import '../widgets/splash_lottie.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.ready, required this.onDone});

  /// True once the auth session has finished restoring the saved login.
  final bool ready;

  /// Called once, when the splash is finished.
  final VoidCallback onDone;

  /// Avoids a one-frame flash when the asset fails to load.
  static const Duration minDuration = Duration(milliseconds: 600);

  /// Safety net only: the artwork normally ends much earlier.
  static const Duration maxDuration = Duration(seconds: 10);

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  LottieComposition? _composition;
  bool _failed = false;

  bool _minElapsed = false;
  bool _animationDone = false;
  bool _capped = false;
  bool _handedOff = false;

  Timer? _minTimer;
  Timer? _capTimer;
  Timer? _hapticTimer;

  /// Frame of the artwork's check seal (the badge tick draws and its ripple
  /// blooms at t=106..136), where a single soft haptic tick punctuates the
  /// seal landing.
  static const int _pulseFrame = 112;

  /// System bars that blend into the light canvas during the artwork:
  /// transparent bar surfaces with dark glyphs on either platform.
  static const SystemUiOverlayStyle _splashBars = SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.dark, // Android: dark glyphs.
    statusBarBrightness: Brightness.light, // iOS: light bg -> dark glyphs.
    systemNavigationBarColor: Colors.transparent,
    systemNavigationBarIconBrightness: Brightness.dark,
    systemNavigationBarContrastEnforced: false,
  );

  @override
  void initState() {
    super.initState();
    // The splash owns the device edge: Android's system bars go transparent
    // and the app draws behind them, so the full-bleed artwork's
    // BoxFit.contain letterboxing never meets mismatched native chrome.
    // (No-ops on platforms without system bars.)
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(_splashBars);
    _controller = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _animationDone = true;
          _maybeHandOff();
        }
      });
    _minTimer = Timer(SplashScreen.minDuration, () {
      _minElapsed = true;
      _maybeHandOff();
    });
    _capTimer = Timer(SplashScreen.maxDuration, () {
      _capped = true;
      _maybeHandOff();
    });
    _load();
  }

  Future<void> _load() async {
    final composition = await loadSplashLottie();
    if (!mounted) return;

    if (composition == null) {
      setState(() => _failed = true);
      _finishAnimation();
      return;
    }

    setState(() => _composition = composition);
    _controller.duration = composition.duration;

    final reduceMotion = WidgetsBinding
        .instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    if (reduceMotion) {
      // Show a readable frame and stop: no motion for users who asked for none.
      _controller.value = 0.55;
      _finishAnimation();
      return;
    }
    _controller.forward();
    _schedulePulseHaptic(composition);
  }

  /// A single soft tick exactly when the artwork's seal lands (~1.87 s in,
  /// frame 112). Reduced-motion skips it (that path never plays the seal),
  /// and the timer is cancelled on dismount like the other splash timers so
  /// it can never buzz after the splash is gone.
  void _schedulePulseHaptic(LottieComposition composition) {
    final span = composition.endFrame - composition.startFrame;
    if (span <= 0) return;
    final progress = (_pulseFrame - composition.startFrame) / span;
    if (progress <= 0 || progress >= 1) return;
    _hapticTimer = Timer(composition.duration * progress, () {
      _hapticTimer = null;
      HapticFeedback.lightImpact();
    });
  }

  void _finishAnimation() {
    _animationDone = true;
    _maybeHandOff();
  }

  void _maybeHandOff() {
    if (!mounted || _handedOff) return;
    if (!widget.ready || !_minElapsed) return;
    if (!_animationDone && !_capped) return;
    _handedOff = true;
    // The app may only appear once the outro has fully played: by the last
    // frame every layer has dissolved and only the bare canvas tone remains,
    // so the fade never mixes app content with artwork content. Stopping is
    // a no-op on the normal (completed) path; it halts a stuck animation in
    // the safety-cap fallback so the fade runs over a still frame.
    _controller.stop();
    widget.onDone();
  }

  @override
  void didUpdateWidget(covariant SplashScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The session finished loading after the artwork: hand off now.
    if (widget.ready && !oldWidget.ready) _maybeHandOff();
  }

  @override
  void dispose() {
    _minTimer?.cancel();
    _capTimer?.cancel();
    _hapticTimer?.cancel();
    // Hand the device edge back to the default (manual) mode the rest of
    // the app assumes. Android 15+ ignores the manual toggle — edge-to-edge
    // is enforced there and the transparent splash styling stays correct.
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The artwork's own background is the app shell background (#FBFAF8,
    // AppTokens.phoneBg), so this Scaffold tone matches it exactly: the
    // crossfade into sign-in/resident hands off with no colour step, and any
    // aspect-ratio letterboxing is invisible.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _splashBars,
      child: Scaffold(
        backgroundColor: AppTokens.phoneBg,
        body: Center(
          // AnimatedOpacity, not a bare swap: the composition decodes async,
          // so without the fade the artwork POPS in over the bare canvas
          // after the decode gap (very visible in debug builds) — the boot
          // read as "white screen, then the splash pops". A short fade
          // materializes it instead; the artwork's own opening frames are
          // blank canvas, so no content is lost mid-fade. The fallback mark
          // fades in on the same driver when the asset can't be read.
          child: AnimatedOpacity(
            opacity: (_composition != null || _failed) ? 1 : 0,
            duration: const Duration(milliseconds: 250),
            curve: AppTokens.ease,
            child: _composition == null
                ? (_failed ? const _FallbackMark() : const SizedBox.shrink())
                : Lottie(
                    composition: _composition,
                    controller: _controller,
                    fit: BoxFit.contain,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Only rendered when the .lottie can't be read. The normal path always
/// shows the original artwork.
class _FallbackMark extends StatelessWidget {
  const _FallbackMark();

  @override
  Widget build(BuildContext context) {
    return Center(child: FlowLogoMark(size: 88));
  }
}
