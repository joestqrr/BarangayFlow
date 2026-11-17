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
  'city_municipality': 'Cabadbaran City',
  'province': 'Agusan Del Norte',
  'accepting_registrations': true,
};

/// A stand-in API. `capture` collects the registration body, `reject` makes
/// `/api/secure/register` fail with per-field errors.
MockClient _server({
  Map<String, dynamic>? capture,
  Map<String, String>? reject,
}) {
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
    if (request.url.path == '/api/secure/username-available') {
      return http.Response(
        jsonEncode({
          'success': true,
          'data': {
            'available': true,
            'message': 'Username is available.',
          },
        }),
        200,
        headers: json,
      );
    }
    if (request.url.path == '/api/secure/register') {
      final body = Map<String, dynamic>.from(
        jsonDecode(request.body) as Map,
      );
      capture
        ?..clear()
        ..addAll(body);
      if (reject != null) {
        return http.Response(
          jsonEncode({
            'success': false,
            'message': 'Please fix the highlighted fields.',
            'errors': reject,
          }),
          422,
          headers: json,
        );
      }
      return http.Response(
        jsonEncode({
          'success': true,
          'data': {
            'challenge': 'challenge-1',
            'purpose': 'registration',
            'email': body['email'],
            'expires_in_minutes': 5,
            'resend_after_seconds': 60,
          },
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

Widget _registerScreen(AuthSession session) {
  return MaterialApp(
    theme: AppTokens.theme(),
    home: Scaffold(
      body: SecureRegisterScreen(
        session: session,
        config: SecureConfig.defaults(),
        onSwitch: () {},
      ),
    ),
  );
}

Future<void> _pick(
  WidgetTester tester,
  String option, {
  int index = 0,
}) async {
  await tester.tap(find.byType(DropdownButtonFormField<String>).at(index));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
}

/// Fills the six steps up to (but not including) the review screen.
///
/// [hasNumber] ticks "I already have a barangay number"; the default leaves it
/// unticked, which is the new-resident path where the app issues the number.
Future<void> _fillRegistration(WidgetTester tester, {bool hasNumber = false}) async {
  // Step 1 — name. The ID field only exists after opting in.
  if (hasNumber) {
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
  }
  final offset = hasNumber ? 1 : 0;
  if (hasNumber) {
    await tester.enterText(find.byType(TextField).at(0), '1234-5678');
  }
  await tester.enterText(find.byType(TextField).at(offset), 'Maria');
  await tester.enterText(find.byType(TextField).at(offset + 2), 'Santos');
  await tester.enterText(find.byType(TextField).at(offset + 3), '1990-05-04');
  await tester.pump();
  await _next(tester);

  // Step 2 — details.
  await _pick(tester, 'Single');
  await tester.enterText(find.byType(TextField).at(0), '12-345678901-2');
  await tester.enterText(find.byType(TextField).at(1), '5');
  await _next(tester);

  // Step 3 — address. The barangay is pre-selected and fills city/province.
  await tester.enterText(find.byType(TextField).at(0), '12 Mabini St');
  // Two dropdowns here: the barangay picker comes first.
  await _pick(tester, 'Purok 1', index: 1);
  await tester.enterText(find.byType(TextField).at(1), '8600');
  await _next(tester);

  // Step 4 — contact and sign-in.
  await tester.enterText(find.byType(TextField).at(0), 'maria@example.com');
  await tester.enterText(find.byType(TextField).at(1), '09171234567');
  await tester.enterText(find.byType(TextField).at(2), 'mariasantos');
  await tester.enterText(find.byType(TextField).at(3), 'Resident123!');
  await tester.enterText(find.byType(TextField).at(4), 'Resident123!');
  // Let the username availability debounce fire so no timer outlives the test.
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pumpAndSettle();
  await _next(tester);

  // Step 5 — security questions.
  await tester.enterText(find.byType(TextField).at(0), 'Mrs Cruz');
  await tester.enterText(find.byType(TextField).at(1), 'Bahay Kubo');
  await tester.enterText(find.byType(TextField).at(2), 'Adobo');
  await _next(tester);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('a registration challenge carries the issued barangay number', () {
    final issued = OtpChallenge.fromJson({
      'challenge': 'c-1',
      'purpose': 'register',
      'id_number': '2026-0042',
    });
    expect(issued.idNumber, '2026-0042');

    // Login and reset challenges carry no number; an empty string means none.
    final other = OtpChallenge.fromJson({'challenge': 'c-2', 'id_number': ''});
    expect(other.idNumber, isNull);
    expect(OtpChallenge.fromJson({'challenge': 'c-3'}).idNumber, isNull);
  });

  SecureConfig withCaptcha() {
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
            config: withCaptcha(),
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

  testWidgets('registration opens on a short step, not a 23-field wall',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      expect(find.text('STEP 1 OF 6'), findsOneWidget);
      expect(find.text('Your name'), findsOneWidget);
      expect(find.text('I already have a barangay number'), findsOneWidget);
      // The number is issued, not typed, unless the resident opts in.
      expect(find.text('ID Number *', findRichText: true), findsNothing);
      // The rest of the form lives on later steps.
      expect(find.text('Password *', findRichText: true), findsNothing);
      expect(find.text('Government ID Number *', findRichText: true),
          findsNothing);
      expect(find.text('Read the Privacy Notice'), findsNothing);
      expect(find.text('Create account'), findsNothing);
      expect(find.text('Next'), findsOneWidget);
    }, () => _server());
  });

  testWidgets('Next refuses to advance until the step is filled in',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      await _next(tester);

      expect(find.text('STEP 1 OF 6'), findsOneWidget);
      expect(find.text('First Name is required.'), findsOneWidget);
      expect(find.text('Please check the highlighted fields.'), findsOneWidget);
      // Nothing was cleared by the failed attempt.
      expect(find.text('Next'), findsOneWidget);
    }, () => _server());
  });

  testWidgets('a walk-in can type the number the barangay already gave them',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      expect(find.text('ID Number *', findRichText: true), findsOneWidget);

      await tester.enterText(find.byType(TextField).at(0), '2022-0042');
      await tester.enterText(find.byType(TextField).at(1), 'Maria');
      await tester.enterText(find.byType(TextField).at(3), 'Santos');
      await tester.enterText(find.byType(TextField).at(4), '1990-05-04');
      await tester.pump();
      await _next(tester);
      expect(find.text('STEP 2 OF 6'), findsOneWidget);

      // Back keeps both the tick and the number.
      await tester.tap(find.text('Back'));
      await tester.pumpAndSettle();
      expect(find.text('2022-0042'), findsOneWidget);
    }, () => _server());
  });

  testWidgets('birthdate opens a calendar instead of demanding a typed date',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.calendar_month_outlined));
      await tester.pumpAndSettle();
      expect(find.text('Select your birthdate'), findsOneWidget);

      await tester.tap(find.text('15').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // The age is derived, never asked for.
      expect(find.textContaining('years old'), findsOneWidget);
      expect(find.byType(DatePickerDialog), findsNothing);
    }, () => _server());
  });

  testWidgets('review shows the details and the POST carries every field',
      (tester) async {
    _surface(tester);
    final captured = <String, dynamic>{};
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      await _fillRegistration(tester);

      // Step 6 — review.
      expect(find.text('STEP 6 OF 6'), findsOneWidget);
      expect(find.text('Maria Santos'), findsOneWidget);
      expect(find.text('Will be issued at registration'), findsOneWidget);
      expect(
        find.textContaining('Cabadbaran City, Agusan Del Norte'),
        findsOneWidget,
      );
      expect(find.textContaining('•••• 9012'), findsOneWidget);

      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      // A new resident sends no number and asks the server to issue one.
      expect(captured['id_number'], '');
      expect(captured['assign_id_number'], isTrue);
      expect(captured['first_name'], 'Maria');
      expect(captured['family_name'], 'Santos');
      expect(captured['birthdate'], '1990-05-04');
      expect(captured['civil_status'], 'Single');
      expect(captured['government_id'], '12-345678901-2');
      expect(captured['years_of_residency'], '5');
      expect(captured['street'], '12 Mabini St');
      expect(captured['purok'], 'Purok 1');
      expect(captured['zip_code'], '8600');
      // Derived from the selected barangay, not retyped by the resident.
      expect(captured['barangay_id'], 3);
      expect(captured['barangay_name'], 'La Union');
      expect(captured['municipality'], 'Cabadbaran City');
      expect(captured['province'], 'Agusan Del Norte');
      expect(captured['country'], 'Philippines');
      expect(captured['email'], 'maria@example.com');
      expect(captured['contact_number'], '09171234567');
      expect(captured['username'], 'mariasantos');
      expect(captured['answers'], {
        '3': 'Mrs Cruz',
        '6': 'Bahay Kubo',
        '8': 'Adobo',
      });
      expect(captured['consent'], isTrue);
      // The honeypot always travels empty.
      expect(captured['website'], '');
    }, () => _server(capture: captured));
  });

  testWidgets('a server field error reopens the step that owns the field',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      await _fillRegistration(tester);
      await tester.tap(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(find.text('STEP 3 OF 6'), findsOneWidget);
      expect(find.text('Please select a valid purok or zone.'), findsOneWidget);
    }, () => _server(reject: {'purok': 'Please select a valid purok or zone.'}));
  });

  testWidgets('a missing city/province falls back to editable fields',
      (tester) async {
    _surface(tester);
    const bare = {
      'id': 3,
      'name': 'La Union',
      'slug': 'la-union-cabadbaran',
      'accepting_registrations': true,
    };
    final server = MockClient((request) async {
      if (request.url.path == '/api/barangays') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [bare],
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    });
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'Maria');
      await tester.enterText(find.byType(TextField).at(2), 'Santos');
      await tester.enterText(find.byType(TextField).at(3), '1990-05-04');
      await tester.pump();
      await _next(tester);
      await _pick(tester, 'Single');
      await tester.enterText(find.byType(TextField).at(0), '12-345678901-2');
      await tester.enterText(find.byType(TextField).at(1), '5');
      await _next(tester);

      // No `city_municipality` on the record, so the address fields appear
      // instead of silently posting an empty city.
      expect(find.text('Municipality / City *', findRichText: true),
          findsOneWidget);
      expect(find.text('Province *', findRichText: true), findsOneWidget);
    }, () => server);
  });
}
