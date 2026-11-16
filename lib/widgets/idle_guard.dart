// IT 107: seeded idle timeout with a one-minute warning.
//
// The server is authoritative: every authenticated request checks the
// session row's `last_seen_at` against the 8-minute timeout. This widget
// mirrors it for the resident: a warning at 7 minutes, sign-out at 8, and a
// "Stay signed in" action that refreshes the server session.
import 'dart:async';

import 'package:flutter/material.dart';

import '../api/auth_session.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';

class SessionIdleGuard extends StatefulWidget {
  const SessionIdleGuard({
    super.key,
    required this.session,
    required this.child,
  });

  final AuthSession session;
  final Widget child;

  @override
  State<SessionIdleGuard> createState() => _SessionIdleGuardState();
}

class _SessionIdleGuardState extends State<SessionIdleGuard> {
  Timer? _warnTimer;
  Timer? _logoutTimer;
  bool _warningOpen = false;
  DateTime _lastArm = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _arm();
  }

  @override
  void didUpdateWidget(SessionIdleGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session ||
        !widget.session.isSignedIn) {
      _arm();
    }
  }

  @override
  void dispose() {
    _warnTimer?.cancel();
    _logoutTimer?.cancel();
    super.dispose();
  }

  void _arm() {
    _warnTimer?.cancel();
    _logoutTimer?.cancel();
    if (!widget.session.isSignedIn) return;
    final minutes = widget.session.idleTimeoutMinutes;
    if (minutes <= 0) return;
    final total = Duration(minutes: minutes);
    final warn = total - const Duration(minutes: 1);
    _warnTimer = Timer(warn.isNegative ? Duration.zero : warn, _showWarning);
    _logoutTimer = Timer(total, _logout);
  }

  void _activity() {
    if (!widget.session.isSignedIn) return;
    final now = DateTime.now();
    // Pointer moves fire constantly; re-arming at most every 5 seconds keeps
    // the timer honest without creating a timer per pixel.
    if (now.difference(_lastArm) < const Duration(seconds: 5)) return;
    _lastArm = now;
    _arm();
  }

  Future<void> _showWarning() async {
    if (!mounted || _warningOpen || !widget.session.isSignedIn) return;
    _warningOpen = true;
    final stay = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final c = AppColors.of(context);
        return AlertDialog(
          title: const Text('Still there?'),
          content: Text(
            'You will be signed out in 1 minute because the page has been '
            'idle. The server enforces the same timeout.',
            style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Sign out'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Stay signed in'),
            ),
          ],
        );
      },
    );
    _warningOpen = false;
    if (!mounted) return;
    if (stay == true) {
      try {
        await widget.session.refreshSession();
      } catch (_) {
        // A network failure still leaves the local session; the next request
        // will re-check the server timeout.
      }
      _arm();
    } else {
      _logout();
    }
  }

  void _logout() {
    if (!widget.session.isSignedIn) return;
    widget.session.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _activity(),
      onPointerMove: (_) => _activity(),
      child: widget.child,
    );
  }
}
