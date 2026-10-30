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

  /// The longest the playhead will wait for the first frame to be *presented*
  /// before starting anyway. Bounded, not tuned: the real signal is
  /// [WidgetsBinding.waitUntilFirstFrameRasterized] — this only stops a
  /// platform that never reports rasterization (widget tests do not rasterize)
  /// from leaving the splash parked on frame 0 forever.
  static const Duration onScreenWait = Duration(milliseconds: 1200);

  /// A short beat after the first frame is presented, before the playhead
  /// moves: the OS launch screen is dismissed *at* that moment and fades out
  /// over roughly this long, so starting instantly still loses the opening
  /// beats of the intro. Invisible — the splash surface and the artwork's own
  /// frame 0 are the same colour (#FBFAF8).
  static const Duration leadIn = Duration(milliseconds: 220);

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
  Timer? _leadTimer;
  Timer? _onScreenTimer;
  Completer<void>? _onScreen;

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
    // The splash owns the device edge: the app draws behind the system bars,
    // so the full-bleed artwork never meets mismatched native chrome. The
    // mode itself is set in main() — before the first frame — so the first
    // frame is already full-screen instead of being laid out with the bars
    // reserving space and then jumping. (No-ops on platforms without bars.)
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
    // The artwork decodes while the splash surface is already up. That surface
    // is the artwork's own background colour, so the wait is invisible.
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

    _adopt(composition);
  }

  /// Installs the artwork and arms the playhead.
  void _adopt(LottieComposition composition) {
    setState(() => _composition = composition);
    _controller.duration = composition.duration;
    _armPlayhead();
  }

  /// Starts the playhead only once the artwork is genuinely on screen.
  ///
  /// A post-frame callback is not that signal: it fires when the frame has
  /// been *built*, which on a cold start — and especially in a debug build,
  /// where the first frame pays the JIT and shader warm-up — can be a second
  /// or more before anything is actually presented. The OS launch screen sits
  /// on top for that whole time. Starting the playhead at "first frame built"
  /// therefore ran the intro behind the cover: by the time the artwork
  /// appeared it was already at the lockup, then the outro dissolved it.
  ///
  /// [WidgetsBinding.waitUntilFirstFrameRasterized] completes when the frame
  /// has really been rasterized, which is the moment the cover starts to
  /// lift. [SplashScreen.onScreenWait] bounds the wait so a platform that
  /// never reports it (widget tests rasterize nothing) cannot strand the
  /// splash, and [SplashScreen.leadIn] then covers the cover's own exit.
  void _armPlayhead() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || _handedOff) return;
      await _whenOnScreen();
      if (!mounted || _handedOff) return;
      _leadTimer = Timer(SplashScreen.leadIn, _play);
    });
  }

  /// Completes when the first frame has been presented, or after
  /// [SplashScreen.onScreenWait] at the latest.
  ///
  /// Hand-rolled rather than `Future.any` so both arms can be released on
  /// dismount: a bare `Future.delayed` would outlive the widget and trip
  /// flutter_test's pending-timer check.
  Future<void> _whenOnScreen() {
    final completer = Completer<void>();
    _onScreen = completer;
    _onScreenTimer = Timer(SplashScreen.onScreenWait, () {
      if (!completer.isCompleted) completer.complete();
    });
    WidgetsBinding.instance.waitUntilFirstFrameRasterized.then((_) {
      if (!completer.isCompleted) completer.complete();
    });
    return completer.future;
  }

  void _play() {
    if (!mounted || _handedOff) return;
    final composition = _composition;
    if (composition == null) return;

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
    _leadTimer?.cancel();
    // Release the on-screen wait so the suspended _armPlayhead continuation
    // can unwind (it bails on `mounted`).
    _onScreenTimer?.cancel();
    if (_onScreen?.isCompleted == false) _onScreen!.complete();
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
    // The artwork's own background is the app shell background (#FBFAF8), so
    // this Scaffold tone matches it exactly: any aspect-ratio letterboxing is
    // invisible (the splash reads as true full-bleed) and the crossfade into
    // sign-in/resident hands off with no colour step.
    //
    // It is deliberately [AppTokens.splashBg] and NOT AppColors.canvas: the
    // artwork is a fixed white surface in both themes, so a palette role here
    // (light #F6F5F1, dark #0E1015) put a tone step between the native launch
    // window and the first Flutter frame — and, in dark mode, a dark band
    // around a white artwork.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: _splashBars,
      child: Scaffold(
        backgroundColor: AppTokens.splashBg,
        body: Center(
          // AnimatedOpacity, not a bare swap: on the fallback path the
          // composition decodes async, so without the fade the artwork POPS
          // in over the bare canvas after the decode gap. The pre-decoded
          // path (main() hands the composition in) starts at opacity 1, so
          // this is a no-op there — the intro is visible from frame 0.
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
