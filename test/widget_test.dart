// Smoke tests: single login, auto-routed by server role (no client toggle).
// No network calls happen until the user taps a button (signed-out cases).
import 'dart:convert';

import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/main.dart';
import 'package:barangay_flow/screens/splash_screen.dart';
import 'package:barangay_flow/theme/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Boots the app through the cold-start splash.
///
/// The final artwork runs 4.0s (216-frame cut + 24-frame staggered outro).
/// Widget tests don't run the asset loader on the fake clock, so the safety
/// cap is what guarantees the hand-off here; the 500ms exit fade follows.
/// The app behind the splash is pre-mounted offstage once the session loads.
Future<void> _boot(WidgetTester tester) async {
  // Defaults only — load() is main()'s job, and these tests care about the
  // signed-out routing, not the stored text size.
  await tester.pumpWidget(BarangayFlowApp(settings: AppSettings()));
  await tester.pump(); // first frame: splash paints
  await tester.pump(SplashScreen.maxDuration + const Duration(seconds: 1));
  await tester.pump(const Duration(milliseconds: 500)); // cross-fade
}

void main() {
  testWidgets('BarangayFlow boots to resident sign-in', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await _boot(tester);
    expect(find.text('Sign in'), findsWidgets);
    expect(find.text('No account yet? Create one'), findsOneWidget);
  });

  testWidgets('Signed-out has no persona toggle (production UI)', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await _boot(tester);
    // Old demo tabs are gone — one login for everyone.
    expect(find.text('Resident'), findsNothing);
    expect(find.text('Staff'), findsNothing);
    expect(find.text('No account yet? Create one'), findsOneWidget);
  });

  test('Staff session resolves to staff role (auto-route input)', () async {
    SharedPreferences.setMockInitialValues({
      'bf_token': 'test-token',
      'bf_user': jsonEncode({
        'email': 'alex.rivera@example.com',
        'role': 'staff',
        'profile': {'full_name': 'Alex Rivera'},
      }),
    });
    final session = AuthSession();
    await session.load();
    expect(session.loaded, isTrue);
    expect(session.isSignedIn, isTrue);
    // main.dart routes staff/admin -> StaffRoot, anything else -> ResidentRoot.
    expect(session.role, 'staff');
  });
}
