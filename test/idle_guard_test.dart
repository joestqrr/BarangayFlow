// IT 107 idle guard: the "Stay signed in" prompt must actually keep the
// session alive, including when the resident is slow to answer it.
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:barangay_flow/widgets/idle_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A session that needs no HTTP: counts the two calls the guard makes.
class _FakeSession extends AuthSession {
  _FakeSession({this.timeout = 8})
      : super(api: ApiClient(baseUrl: 'http://test.local')) {
    idleTimeoutSeconds = timeout;
  }

  final int timeout;
  bool _in = true;
  int refreshCount = 0;
  int signOutCount = 0;

  @override
  bool get isSignedIn => _in;

  @override
  Future<void> refreshSession() async {
    refreshCount += 1;
    _in = true;
    notifyListeners();
  }

  @override
  Future<void> signOut() async {
    signOutCount += 1;
    _in = false;
    notifyListeners();
  }
}

Widget _wrap(AuthSession session) => MaterialApp(
      theme: AppTokens.theme(),
      home: Scaffold(
        body: SessionIdleGuard(
          session: session,
          child: const Text('the app'),
        ),
      ),
    );

void main() {
  testWidgets('pressing "Stay signed in" keeps the session alive',
      (tester) async {
    final session = _FakeSession(timeout: 8);
    await tester.pumpWidget(_wrap(session));
    await tester.pump();

    // The warning opens about two-thirds through the window.
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Still there?'), findsOneWidget);
    expect(session.signOutCount, 0);

    // Answering while the countdown is still running keeps the session. The
    // old code fired its own timer behind the dialog, so this press arrived
    // after the session was already gone.
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Stay signed in'));
    await tester.pump();
    await tester.pump();

    expect(session.isSignedIn, isTrue);
    expect(session.refreshCount, 1, reason: 'the server session is refreshed');
    expect(session.signOutCount, 0);
    expect(find.text('the app'), findsOneWidget);
  });

  testWidgets('an unanswered prompt still ends at the deadline', (tester) async {
    final session = _FakeSession(timeout: 8);
    await tester.pumpWidget(_wrap(session));
    await tester.pump();

    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Still there?'), findsOneWidget);

    // Choosing "Sign out" ends the session immediately.
    await tester.tap(find.text('Sign out'));
    await tester.pump();
    await tester.pump();
    expect(session.signOutCount, 1);
    expect(session.isSignedIn, isFalse);
  });

  testWidgets('the prompt shows a live countdown', (tester) async {
    final session = _FakeSession(timeout: 9);
    await tester.pumpWidget(_wrap(session));
    await tester.pump();

    // The warning opens a third of the way from the end: 3 seconds left.
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('3 seconds left'), findsOneWidget);
    expect(find.text('Sign out'), findsOneWidget);
    expect(find.text('Stay signed in'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2 seconds left'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1 second left'), findsOneWidget);

    // Still signed in until the countdown actually ends.
    expect(session.signOutCount, 0);
  });

  testWidgets('the countdown reaching zero signs the resident out',
      (tester) async {
    final session = _FakeSession(timeout: 9);
    await tester.pumpWidget(_wrap(session));
    await tester.pump();

    await tester.pump(const Duration(seconds: 6));
    expect(find.text('3 seconds left'), findsOneWidget);

    // Nobody answers. The prompt itself ends the session at zero.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(session.signOutCount, 1);
    expect(session.isSignedIn, isFalse);
    expect(find.text('Still there?'), findsNothing);
  });

  testWidgets('the countdown progress bar empties as time runs out',
      (tester) async {
    final session = _FakeSession(timeout: 9);
    await tester.pumpWidget(_wrap(session));
    await tester.pump();

    await tester.pump(const Duration(seconds: 6));
    LinearProgressIndicator bar() =>
        tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );

    // 3 of 3 seconds left: the bar is full, then shrinks each second.
    expect(find.text('3 seconds left'), findsOneWidget);
    expect(bar().value, closeTo(1.0, 0.001));

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2 seconds left'), findsOneWidget);
    expect(bar().value, closeTo(2 / 3, 0.001));

    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1 second left'), findsOneWidget);
    expect(bar().value, closeTo(1 / 3, 0.001));
    // No exception means the row laid out inside the dialog at every step.
    expect(tester.takeException(), isNull);
  });

  testWidgets('a dead server session signs out even if Stay was pressed',
      (tester) async {
    // Answering late is not enough: the server owns the timeout, so a 401 on
    // refresh means the session is already gone.
    final session = _DeadSession(timeout: 8);
    await tester.pumpWidget(_wrap(session));
    await tester.pump();

    await tester.pump(const Duration(seconds: 6));
    await tester.tap(find.text('Stay signed in'));
    await tester.pump();
    await tester.pump();

    expect(session.signOutCount, 1);
    expect(session.isSignedIn, isFalse);
  });
}

/// A session whose server row has already expired.
class _DeadSession extends _FakeSession {
  _DeadSession({super.timeout});

  @override
  Future<void> refreshSession() async {
    throw ApiException('Session expired. Please sign in again.', 401);
  }
}
