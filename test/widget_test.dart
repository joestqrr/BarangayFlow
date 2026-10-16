// Phase 6 smoke test: signed-out boot shows the Login screen (no network
// calls happen until the user taps a button).
import 'package:barangay_flow/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('BarangayFlow boots to resident sign-in', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const BarangayFlowApp());
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Sign in'), findsWidgets);
    expect(find.text('No account yet? Create one'), findsOneWidget);
  });
}
