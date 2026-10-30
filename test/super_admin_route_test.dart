// Phase A: a platform (`super_admin`) account has no barangay, so it must not
// land on a barangay dashboard. Boot the real app with a super_admin session
// and check the platform screen is what appears.
import 'dart:convert';

import 'package:barangay_flow/main.dart';
import 'package:barangay_flow/screens/splash_screen.dart';
import 'package:barangay_flow/theme/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _boot(WidgetTester tester) async {
  await tester.pumpWidget(BarangayFlowApp(settings: AppSettings()));
  await tester.pump();
  await tester.pump(SplashScreen.maxDuration + const Duration(seconds: 1));
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('super_admin is routed to the platform screen, not a barangay',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'bf_token': 'test-token',
      'bf_user': jsonEncode({
        'email': 'admin@example.com',
        'role': 'super_admin',
        'is_active': true,
        'barangay': null,
        'permissions': <String>[],
        'profile': {'full_name': 'Platform Admin'},
      }),
    });

    await _boot(tester);

    expect(
      find.text('Platform administration is not yet available'),
      findsOneWidget,
    );
    expect(find.text('admin@example.com'), findsOneWidget);
    // Not the resident sign-in, and not the barangay dashboard.
    expect(find.text('No account yet? Create one'), findsNothing);
    expect(find.text('Sign out'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a resident session still lands on the resident app',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'bf_token': 'test-token',
      'bf_user': jsonEncode({
        'email': 'maria.santos@example.com',
        'role': 'resident',
        'is_active': true,
        'barangay': {'id': 1, 'name': 'Poblacion 9', 'slug': 'poblacion-9'},
        'permissions': <String>[],
        'profile': {'full_name': 'Maria Santos'},
      }),
    });

    await _boot(tester);

    expect(
      find.text('Platform administration is not yet available'),
      findsNothing,
    );
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
