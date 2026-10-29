// BarangayFlow: resident app + staff dashboard, both on the live API.
// Single login, auto-routed by the server-side role (never a client toggle).
import 'dart:async';

import 'package:flutter/material.dart';

import 'api/api_config.dart';
import 'api/auth_session.dart';
import 'api/prefetch.dart';
import 'screens/platform/platform_admin.dart';
import 'screens/resident/resident_app.dart';
import 'screens/splash_screen.dart';
import 'screens/staff/staff_app.dart';
import 'theme/app_tokens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A server address saved on this device wins over the build default.
  await loadServerOverride();
  runApp(const BarangayFlowApp());
}

class BarangayFlowApp extends StatefulWidget {
  const BarangayFlowApp({super.key});
  @override
  State<BarangayFlowApp> createState() => _BarangayFlowAppState();
}

class _BarangayFlowAppState extends State<BarangayFlowApp> {
  late final AuthSession session;

  /// Splash is a cold-boot-only event: once it hands off it never returns,
  /// not on sign-in, sign-out, or app resume.
  bool _splashDone = false;

  /// The splash subtree stays mounted through its 500ms exit fade, then
  /// unmounts (it is fully transparent by then — pure cleanup).
  bool _splashGone = false;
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
    // A platform admin has no barangay, so the barangay dashboard would be
    // empty (or crash on a null tenant). Route it to an explicit screen.
    if (role == 'super_admin') {
      return PlatformAdminScreen(session: session);
    }
    if (role == 'staff' || role == 'admin') {
      return StaffRoot(session: session);
    }
    return ResidentRoot(session: session);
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
    return MaterialApp(
      title: 'BarangayFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTokens.theme(),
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
    );
  }
}
