// BarangayFlow: resident app + staff dashboard, both on the live API.
// Single login, auto-routed by the server-side role (never a client toggle).
import 'dart:async';

import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api/auth_session.dart';
import 'api/prefetch.dart';
import 'screens/platform/platform_admin.dart';
import 'screens/resident/resident_app.dart';
import 'screens/splash_screen.dart';
import 'screens/staff/staff_app.dart';
import 'theme/app_settings.dart';
import 'theme/app_tokens.dart';
import 'widgets/theme_reveal.dart';
import 'widgets/idle_guard.dart';

/// Opt-in preview of the cold-boot artwork in a browser:
/// `flutter run -d chrome --dart-define=SPLASH_ON_WEB=true`.
/// Off by default — see [_splashPlatform].
const bool _splashOnWeb = bool.fromEnvironment('SPLASH_ON_WEB');

/// The cold-boot artwork is a *phone* moment: it exists to cover the first
/// frame on a device that has nothing else to show. A browser or desktop
/// window already has a window, a tab and a URL to look at, so four seconds
/// of Lottie there is just a delay before the login screen — the staff
/// dashboard opens in a browser and was paying it on every page load.
///
/// `kIsWeb` is checked first because `defaultTargetPlatform` reports the
/// browser's host OS (so mobile Chrome would otherwise qualify). Web is off
/// unless [_splashOnWeb] was set at build time, so the splash can still be
/// reviewed in Chrome without changing the shipped behaviour.
bool get _splashPlatform =>
    kIsWeb
        ? _splashOnWeb
        : (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Full-bleed from the very first Flutter frame. The artwork is meant to be
  // drawn behind the system bars, so the bars have to be transparent *before*
  // that frame is laid out — doing it in SplashScreen.initState was one frame
  // too late, and the first frame reserved status-bar height before the
  // artwork jumped up under it.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // Settings are loaded before the first frame too: the splash and the screen
  // behind it are already laid out at the resident's chosen text size, so
  // nothing reflows (and no flash of default-sized copy) at the handoff.
  //
  // Deliberately *not* waiting for the splash artwork here. It was tried: the
  // composition was decoded before runApp so the first frame could already
  // show it, but that pushes the first Flutter frame back by the whole decode,
  // which keeps the OS launch screen up that much longer. The artwork loads
  // inside SplashScreen instead, and the splash surface is the artwork's own
  // background colour, so the wait is invisible — see
  // SplashScreen._armPlayhead, which holds the playhead until the frame is
  // actually presented so the intro cannot play behind the launch screen.
  final settings = AppSettings();
  await settings.load();

  runApp(BarangayFlowApp(settings: settings));
}

class BarangayFlowApp extends StatefulWidget {
  const BarangayFlowApp({super.key, required this.settings});

  /// Display preferences (text size now, theme mode with dark mode).
  /// Owned by main() for the life of the process — never disposed here.
  final AppSettings settings;

  @override
  State<BarangayFlowApp> createState() => _BarangayFlowAppState();
}

class _BarangayFlowAppState extends State<BarangayFlowApp> {
  late final AuthSession session;

  /// Splash is a cold-boot-only event: once it hands off it never returns,
  /// not on sign-in, sign-out, or app resume. Off the splash platforms it
  /// starts already handed off, so the app is on-stage from the first frame.
  bool _splashDone = !_splashPlatform;

  /// The splash subtree stays mounted through its 500ms exit fade, then
  /// unmounts (it is fully transparent by then — pure cleanup).
  bool _splashGone = !_splashPlatform;
  Timer? _splashFadeTimer;

  @override
  void initState() {
    super.initState();
    session = AuthSession();
    session.addListener(_refresh);
    session.load();
  }

  void _refresh() {
    if (mounted) setState(() {});
    // Splash prefetch: when the session finishes loading (mid-artwork) or
    // the user signs in, warm the exact fetch-cache keys the handoff screen
    // reads — see lib/api/prefetch.dart. Idempotent and error-invisible;
    // it can never delay or alter the handoff.
    warmFirstScreen(session);
  }

  void _finishSplash() {
    if (!mounted || _splashDone) return;
    setState(() => _splashDone = true);
    // Drop the (fully transparent) splash subtree once its exit fade ends.
    _splashFadeTimer = Timer(const Duration(milliseconds: 550), () {
      if (mounted) setState(() => _splashGone = true);
    });
  }

  /// The screen behind the splash. Kept under one key so signing in/out
  /// swaps content without re-running the splash transition.
  Widget _home() {
    if (!session.loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (!session.isSignedIn) {
      return ResidentRoot(session: session);
    }
    final role = session.role;
    final Widget content;
    // A platform admin has no barangay, so the barangay dashboard would be
    // empty (or crash on a null tenant). Route it to an explicit screen.
    if (role == 'super_admin') {
      content = PlatformAdminScreen(session: session);
    } else if (role == 'staff' || role == 'admin') {
      content = StaffRoot(session: session);
    } else {
      content = ResidentRoot(session: session);
    }
    // Only guard once the splash has handed off. The app is built off-stage
    // behind the splash, and the splash run is not user idleness — with a
    // short timeout it would otherwise sign the resident out before they ever
    // saw the screen.
    if (!_splashDone) return content;
    return SessionIdleGuard(session: session, child: content);
  }

  @override
  void dispose() {
    _splashFadeTimer?.cancel();
    session.removeListener(_refresh);
    session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The scope sits ABOVE MaterialApp so pushed routes and dialogs — which
    // build under its Navigator — can read the settings, not just this tree.
    return AppSettingsScope(
      settings: widget.settings,
      child: AnimatedBuilder(
        animation: widget.settings,
        builder: (context, _) => MaterialApp(
          title: 'BarangayFlow',
          debugShowCheckedModeBanner: false,
          theme: AppTokens.theme(),
          darkTheme: AppTokens.darkTheme(),
          themeMode: widget.settings.themeMode,
          // The palette snaps between two discrete role sets, so a lerped
          // ThemeData would spend 200ms half-way between them — surfaces
          // fading while text colours jump. 1ms lands on the next frame
          // (Duration.zero makes the implicit animation complete inside the
          // update pass, which is not worth the risk for the same result).
          // The jump itself is covered by ThemeReveal: a sheet of the outgoing
          // canvas opens up from the pill the resident tapped, so the new
          // palette blooms in instead of flipping.
          themeAnimationDuration: const Duration(milliseconds: 1),
          // Root text-size override: one TextScaler here rescales every
          // Text in the app. Screens keep their own type scale; the
          // resident's choice (and the OS setting) multiply on top of it.
          //
          // ThemeReveal sits outermost: it has to paint over pushed routes
          // and dialogs (it is above the Navigator, unlike anything inside a
          // screen) and it must not be rebuilt by text-size steps.
          builder: (context, child) => ThemeReveal(
            settings: widget.settings,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: widget.settings.textScalerFor(context),
              ),
              child: child ?? const SizedBox.shrink(),
            ),
          ),
          // No client-side persona switch. The signed-out user gets one
          // login; once signed in the server role decides the shell.
          home: AnimatedBuilder(
            animation: session,
            builder: (context, _) {
              // Handoff: the app is built behind the splash (offstage, tickers
              // muted) so its first build/layout — blur shells, lists, entrance
              // staggers — is paid while the artwork plays, not inside the fade
              // where it used to drop frames. The splash plays its staggered
              // outro to the very last frame, leaving only the bare canvas tone,
              // and only then flips the app on-stage and fades out over it. One
              // plain crossfade, no stagger, no slide — just the fade.
              return Stack(
                textDirection: TextDirection.ltr,
                children: [
                  if (session.loaded)
                    Positioned.fill(
                      child: TickerMode(
                        enabled: _splashDone,
                        child: Offstage(
                          offstage: !_splashDone,
                          child: KeyedSubtree(
                            key: const ValueKey('app'),
                            child: _home(),
                          ),
                        ),
                      ),
                    ),
                  // The splash stays mounted through its exit fade so the
                  // handoff remains a plain crossfade; it unmounts fully
                  // transparent 550ms after handoff.
                  if (!_splashGone)
                    Positioned.fill(
                      child: AnimatedOpacity(
                        opacity: _splashDone ? 0 : 1,
                        duration: const Duration(milliseconds: 500),
                        child: IgnorePointer(
                          ignoring: _splashDone,
                          child: SplashScreen(
                            key: const ValueKey('splash'),
                            ready: session.loaded,
                            onDone: _finishSplash,
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
