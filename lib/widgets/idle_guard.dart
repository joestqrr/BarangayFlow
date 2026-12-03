// IT 107: seeded idle timeout with a countdown warning.
//
// The server is authoritative: every authenticated request checks the
// session row's `last_seen_at` against the idle timeout. This widget mirrors
// it for the resident: a warning before the deadline, sign-out at it, and a
// "Stay signed in" action that refreshes the server session.
//
// The timeout is expressed in seconds, so the same widget works for a
// 10-second demo and a multi-minute production setting.
import 'dart:async';

import 'package:flutter/material.dart';

import '../api/api_client.dart';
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

  /// How far ahead of the deadline the prompt opens. Stored because the
  /// countdown shown in the prompt is derived from it.
  Duration _warnBefore = Duration.zero;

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
    final seconds = widget.session.idleTimeoutSeconds;
    if (seconds <= 0) return;
    final total = Duration(seconds: seconds);
    // Warn one minute before the deadline — but never later than a third of
    // the window. A fixed one-minute lead is longer than a 10-second demo
    // timeout, which would fire the dialog the moment the session starts.
    var lead = const Duration(minutes: 1);
    if (lead > total ~/ 3) lead = total ~/ 3;
    _warnBefore = lead;
    final warnAfter = total - lead;
    _warnTimer = Timer(warnAfter, _showWarning);
    _logoutTimer = Timer(total, _logout);
  }

  void _activity() {
    if (!widget.session.isSignedIn) return;
    final now = DateTime.now();
    // Pointer moves fire constantly; re-arming at a fraction of the window
    // keeps the timer honest without creating a timer per pixel. A fixed
    // 5-second throttle would consume most of a 10-second demo timeout.
    final throttle = Duration(
      seconds: (widget.session.idleTimeoutSeconds ~/ 4).clamp(1, 5),
    );
    if (now.difference(_lastArm) < throttle) return;
    _lastArm = now;
    _arm();
  }

  Future<void> _showWarning() async {
    if (!mounted || _warningOpen || !widget.session.isSignedIn) return;
    _warningOpen = true;
    // The hard deadline is handed to the countdown in the prompt: the dialog
    // now *is* the timer, shown rather than hidden. That fixes both halves of
    // the old race — the countdown cannot fire behind the dialog, and the
    // resident can see exactly how long is left before signing out.
    _logoutTimer?.cancel();
    _logoutTimer = null;
    // How long is left right now. _arm() opens this prompt one `lead` before
    // the deadline, so the time remaining *is* the lead.
    final remaining = _warnBefore.inSeconds;
    if (remaining <= 0) {
      // A timeout shorter than the warning lead leaves nothing to count; do not
      // show a dialog that is already at zero.
      _warningOpen = false;
      _logout();
      return;
    }
    final stay = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => _StaySignedInDialog(seconds: remaining),
    );
    _warningOpen = false;
    if (!mounted) return;
    if (stay == true) {
      // Refreshing is what actually keeps the session: the server moves
      // `last_seen_at` forward. A 401 means it is already gone server-side
      // (answered too late, or revoked), so signing out locally is the honest
      // outcome. Any other failure is just a bad connection, and the local
      // session is kept so a moment offline does not cost the resident their
      // work — the next request re-checks the server either way.
      var dead = false;
      try {
        await widget.session.refreshSession();
      } on ApiException catch (e) {
        dead = e.status == 401;
      } catch (_) {
        dead = false;
      }
      if (!mounted) return;
      if (dead) {
        _logout();
      } else {
        _arm();
      }
    } else {
      // Either "Sign out" or the countdown reaching zero.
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

/// The idle prompt: a visible countdown that signs the resident out at zero.
///
/// Pops `true` for "Stay signed in" and `false` for everything else — "Sign
/// out" and the countdown running out are the same outcome, so the caller does
/// not have to tell them apart.
class _StaySignedInDialog extends StatefulWidget {
  const _StaySignedInDialog({required this.seconds});

  final int seconds;

  @override
  State<_StaySignedInDialog> createState() => _StaySignedInDialogState();
}

class _StaySignedInDialogState extends State<_StaySignedInDialog> {
  late int _left = widget.seconds;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_left <= 1) {
        timer.cancel();
        // Zero reached: end the session. The guard stops a pop after the
        // dialog is already gone.
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop(false);
        }
        return;
      }
      setState(() => _left -= 1);
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    // A production timeout warns a whole minute out; "60 seconds left" reads
    // worse than "1 minute left" for the same number.
    final label = _left >= 60
        ? '${_left ~/ 60} minute${_left ~/ 60 == 1 ? '' : 's'} left'
        : _left == 1
            ? '1 second left'
            : '$_left seconds left';
    return AlertDialog(
      title: const Text('Still there?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'You have been idle. Choose "Stay signed in" to keep working, or '
            'this session ends when the countdown reaches zero.',
            style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(Icons.timer_outlined, size: 16, color: c.red),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  fontSize: AppTokens.fsBody,
                  fontWeight: FontWeight.w800,
                  color: c.red,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              // Counts down, so the bar empties as the deadline approaches.
              value: widget.seconds == 0 ? 0 : _left / widget.seconds,
              minHeight: 6,
              color: c.red,
              backgroundColor: c.red.withValues(alpha: 0.18),
            ),
          ),
        ],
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
  }
}
