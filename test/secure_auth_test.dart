// Phase 2 widget smoke tests for the IT 107 secure auth screens.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/secure_auth.dart';
import 'package:barangay_flow/screens/resident/secure_auth.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _barangay = {
  'id': 3,
  'name': 'La Union',
  'slug': 'la-union-cabadbaran',
  'accepting_registrations': true,
};

MockClient _server() {
  return MockClient((request) async {
    const json = {'content-type': 'application/json'};
    if (request.url.path == '/api/barangays') {
      return http.Response(
        jsonEncode({
          'success': true,
          'data': [_barangay],
        }),
        200,
        headers: json,
      );
    }
    return http.Response('{}', 404);
  });
}

void _surface(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  SecureConfig _withCaptcha() {
    final base = SecureConfig.defaults();
    return SecureConfig(
      systemName: base.systemName,
      privacyVersion: base.privacyVersion,
      minUsername: base.minUsername,
      maxUsername: base.maxUsername,
      minPassword: base.minPassword,
      maxPassword: base.maxPassword,
      maxName: base.maxName,
      idleTimeoutMinutes: base.idleTimeoutMinutes,
      otpExpiryMinutes: base.otpExpiryMinutes,
      recaptchaSiteKey: 'test-site-key',
      recaptchaEnabled: true,
      questions: base.questions,
      civilStatusOptions: base.civilStatusOptions,
      purokOptions: base.purokOptions,
      nameExtensionOptions: base.nameExtensionOptions,
    );
  }

  testWidgets('CAPTCHA opens in a sized dialog instead of inline',
      (tester) async {
    _surface(tester);
    final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTokens.theme(),
        home: Scaffold(
          body: SecureLoginScreen(
            session: session,
            config: _withCaptcha(),
            onSwitch: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The form shows a button, so Google's widget can never be squeezed into
    // the sign-in column.
    expect(find.text('Verify'), findsOneWidget);
    await tester.tap(find.text('Verify'));
    await tester.pumpAndSettle();

    expect(find.text('Confirm you are not a robot'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('login shows username, password and the CAPTCHA', (tester) async {
    _surface(tester);
    final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTokens.theme(),
        home: Scaffold(
          body: SecureLoginScreen(
            session: session,
            config: SecureConfig.defaults(),
            onSwitch: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsWidgets);
    expect(find.text('Username *', findRichText: true), findsOneWidget);
    expect(find.text('Password *', findRichText: true), findsOneWidget);
    expect(find.text("I'm not a robot"), findsOneWidget);
  });

  testWidgets('registration lists the core and BarangayFlow fields',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTokens.theme(),
          home: Scaffold(
            body: SecureRegisterScreen(
              session: session,
              config: SecureConfig.defaults(),
              onSwitch: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('ID Number *', findRichText: true), findsOneWidget);
      expect(
        find.text('Government ID Number *', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Civil Status *', findRichText: true), findsOneWidget);
      expect(find.text('Purok / Zone *', findRichText: true), findsOneWidget);
      expect(
        find.text(
          'Q3. Who was your favorite teacher in high school? *',
          findRichText: true,
        ),
        findsOneWidget,
      );
      expect(find.text('Create account'), findsOneWidget);
      expect(find.text('Read the Privacy Notice'), findsOneWidget);
    }, _server);
  });
}
