// Server address override: normalize rules, persistence, ApiClient pickup,
// and the sign-in control that drives it.
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/api_config.dart';
import 'package:barangay_flow/main.dart';
import 'package:barangay_flow/screens/splash_screen.dart';
import 'package:barangay_flow/theme/app_settings.dart';
import 'package:barangay_flow/widgets/server_address.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await clearServerOverride();
  });

  tearDown(() async {
    await clearServerOverride();
  });

  group('normalizeBaseUrl', () {
    test('adds a scheme and strips trailing slashes', () {
      expect(normalizeBaseUrl(' 192.168.1.50:5000/ '), 'http://192.168.1.50:5000');
      expect(normalizeBaseUrl('http://10.0.2.2:5000'), 'http://10.0.2.2:5000');
      expect(normalizeBaseUrl('https://api.example.com/'), 'https://api.example.com');
    });

    test('rejects blank and unusable input', () {
      expect(normalizeBaseUrl(''), '');
      expect(normalizeBaseUrl('   '), '');
      expect(normalizeBaseUrl('///'), '');
    });
  });

  test('requests use the build default until an override is saved', () async {
    expect(hasServerOverride, isFalse);
    expect(resolvedApiBaseUrl, apiBaseUrl);
    expect(ApiClient().baseUrl, apiBaseUrl);

    await saveServerOverride('10.0.2.2:5000');

    expect(hasServerOverride, isTrue);
    expect(resolvedApiBaseUrl, 'http://10.0.2.2:5000');
    // New clients (every authed request builds one) follow the new address.
    expect(ApiClient().baseUrl, 'http://10.0.2.2:5000');
    expect(serverAuthority, '10.0.2.2:5000');

    await clearServerOverride();
    expect(hasServerOverride, isFalse);
    expect(ApiClient().baseUrl, apiBaseUrl);
  });

  test('override survives a restart (persisted and reloaded)', () async {
    await saveServerOverride('192.168.1.50:5000');
    await loadServerOverride();
    expect(resolvedApiBaseUrl, 'http://192.168.1.50:5000');
  });

  test('unusable stored value falls back to the default', () async {
    SharedPreferences.setMockInitialValues({'bf_api_base_url': '   '});
    await loadServerOverride();
    expect(resolvedApiBaseUrl, apiBaseUrl);
  });

  testWidgets('dialog saves a new address', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ServerAddressLink())),
    );
    expect(find.textContaining('Server:'), findsOneWidget);

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Server address'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '192.168.1.99:5000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(resolvedApiBaseUrl, 'http://192.168.1.99:5000');
    // Dialog closed, link now reflects the saved address.
    expect(find.text('Server address'), findsNothing);
    expect(find.textContaining('192.168.1.99:5000'), findsOneWidget);
  });

  testWidgets('dialog reset restores the build default',
      (WidgetTester tester) async {
    await saveServerOverride('192.168.1.99:5000');
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ServerAddressLink())),
    );

    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use default'));
    await tester.pumpAndSettle();

    expect(hasServerOverride, isFalse);
    expect(resolvedApiBaseUrl, apiBaseUrl);
  });

  testWidgets('sign-in screen shows the server control',
      (WidgetTester tester) async {
    await tester.pumpWidget(BarangayFlowApp(settings: AppSettings()));
    // Splash: full 4.8s artwork (or the safety cap when the asset doesn't
    // load in a widget test) + 420ms outro cross-fade.
    await tester.pump();
    await tester.pump(SplashScreen.maxDuration + const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Change'), findsOneWidget);
    expect(find.textContaining('Server:'), findsOneWidget);
  });
}
