// Phase 2 widget smoke tests for the IT 107 secure auth screens.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/secure_auth.dart';
import 'package:barangay_flow/screens/resident/secure_auth.dart';
import 'package:barangay_flow/screens/resident/secure_auth_widgets.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:barangay_flow/widgets/common.dart';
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
  'purok_count': 12,
};

/// A stand-in API. `capture` collects the registration body, `reject` makes
/// `/api/secure/register` fail with per-field errors.
MockClient _server({
  Map<String, dynamic>? capture,
  Map<String, String>? reject,
  List<Map<String, dynamic>>? barangays,
  bool rejectLogin = false,
  bool lockOut = false,
  bool lockOnLastAttempt = false,
}) {
  return MockClient((request) async {
    const json = {'content-type': 'application/json'};
    if (request.url.path == '/api/secure/login') {
      if (lockOnLastAttempt) {
        // What the server really returns on the third wrong password: 401,
        // the counter at its maximum, and a retry_after.
        return http.Response(
          jsonEncode({
            'success': false,
            'message': 'Invalid username or password.',
            'failed_attempts': 3,
            'max_attempts': 3,
            'lockout_tier': 1,
            'retry_after': 18,
          }),
          401,
          headers: json,
        );
      }
      if (lockOut) {
        return http.Response(
          jsonEncode({
            'success': false,
            'message': 'Too many failed attempts. Try again in 18 seconds.',
            'retry_after': 18,
            'failed_attempts': 3,
            'max_attempts': 3,
            'lockout_tier': 1,
          }),
          423,
          headers: json,
        );
      }
      if (rejectLogin) {
        return http.Response(
          jsonEncode({
            'success': false,
            'message': 'Invalid username or password.',
            'failed_attempts': 1,
            'max_attempts': 3,
          }),
          401,
          headers: json,
        );
      }
    }
    if (request.url.path == '/api/barangays') {
      return http.Response(
        jsonEncode({
          'success': true,
          'data': barangays ?? [_barangay],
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
Future<void> _fillRegistration(WidgetTester tester) async {
  // Step 1 — name.
  await tester.enterText(find.byType(TextField).at(0), 'Maria');
  await tester.enterText(find.byType(TextField).at(2), 'Santos');
  await tester.enterText(find.byType(TextField).at(3), '1990-05-04');
  await tester.pump();
  await _next(tester);

  // Step 2 — details.
  await _pick(tester, 'Single');
  // The kind decides the number's shape; PhilHealth keeps the established
  // 2-9-1 sample the rest of this test asserts on.
  await _pick(tester, 'PhilHealth ID', index: 1);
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
      idleTimeoutSeconds: base.idleTimeoutSeconds,
      maxLoginAttempts: base.maxLoginAttempts,
      lockoutTiers: base.lockoutTiers,
      otpExpiryMinutes: base.otpExpiryMinutes,
      recaptchaSiteKey: 'test-site-key',
      recaptchaEnabled: true,
      questions: base.questions,
      civilStatusOptions: base.civilStatusOptions,
      purokOptions: base.purokOptions,
      nameExtensionOptions: base.nameExtensionOptions,
      governmentIdTypes: base.governmentIdTypes,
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
    expect(find.text('Forgot password?'), findsOneWidget);

    // The username hint must not look like an email: the account signs in with
    // a username, and "juan@example.com" made the field read as an address
    // with the password underneath it.
    final usernameField = tester.widget<TextField>(find.byType(TextField).at(0));
    expect(usernameField.decoration?.hintText, 'juandelacruz');
    expect(usernameField.decoration?.hintText, isNot(contains('@')));
    expect(
      tester.widget<TextField>(find.byType(TextField).at(1)).decoration?.hintText,
      '***********',
    );

    // It sits BELOW the password input, not on its label row.
    final passwordBox = tester.getRect(find.byType(TextField).at(1));
    final forgot = tester.getRect(find.text('Forgot password?'));
    expect(forgot.top, greaterThan(passwordBox.bottom));
    final captcha = tester.getRect(find.text('CAPTCHA *', findRichText: true));
    expect(forgot.bottom, lessThan(captcha.top));

    // ...and it is right-aligned under the field's trailing edge (the 6px is
    // the TextButton's own horizontal padding).
    expect(passwordBox.right - forgot.right, inInclusiveRange(0, 8));
    // It hugs the field, symmetric above and below: one 44px touch row whose
    // label is centred, instead of the 33px that two stacked paddings opened.
    expect(forgot.top - passwordBox.bottom, lessThanOrEqualTo(15));
    expect(captcha.top - forgot.bottom, lessThanOrEqualTo(15));
    // The tight spacing must not cost the touch target: the link still has to
    // be a real finger target (A11Y-1), not just 17px of text.
    final linkBox = tester.getRect(find.ancestor(
      of: find.text('Forgot password?'),
      matching: find.byType(TextButton),
    ));
    expect(linkBox.height, greaterThanOrEqualTo(AppTokens.minTapTarget));

    // The server-address control is gone from the form entirely.
    expect(find.textContaining('Server:'), findsNothing);
    expect(find.text('Change'), findsNothing);
  });

  testWidgets('a wrong password marks the fields instead of adding a card',
      (tester) async {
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

    await tester.enterText(find.byType(TextField).at(0), 'juandelacruz');
    await tester.enterText(find.byType(TextField).at(1), 'WrongPass1!');

    await http.runWithClient(() async {
      await tester.tap(find.text('Sign in').last);
      await tester.pumpAndSettle();
    }, () => _server(rejectLogin: true));

    // The message sits under the password box; no red card above the button.
    expect(find.text('Invalid username or password.'), findsOneWidget);
    // Both boxes are outlined red: the server refuses to say which was wrong,
    // so neither may look accepted.
    final username = tester.widget<TextField>(find.byType(TextField).at(0));
    final password = tester.widget<TextField>(find.byType(TextField).at(1));
    expect(username.decoration?.enabledBorder, isNotNull);
    expect(password.decoration?.errorText, 'Invalid username or password.');

    // Correcting the password drops the stale refusal immediately.
    await tester.enterText(find.byType(TextField).at(1), 'RightPass1!');
    await tester.pump();
    expect(find.text('Invalid username or password.'), findsNothing);
  });

  testWidgets('a failed sign-in clears the CAPTCHA without pressing Reset',
      (tester) async {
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

    // Tick the dev checkbox (reCAPTCHA is off in the default config, so the
    // plain checkbox stands in for the widget).
    await tester.tap(find.text("I'm not a robot"));
    await tester.pumpAndSettle();
    var box = tester.widget<CheckboxListTile>(find.byType(CheckboxListTile));
    expect(box.value, isTrue);

    await tester.enterText(find.byType(TextField).at(0), 'juandelacruz');
    await tester.enterText(find.byType(TextField).at(1), 'WrongPass1!');

    await http.runWithClient(() async {
      await tester.tap(find.text('Sign in').last);
      await tester.pumpAndSettle();
    }, () => _server(rejectLogin: true));

    // The token was spent by the attempt, so the box has cleared itself. The
    // resident does not have to find and press Reset.
    box = tester.widget<CheckboxListTile>(find.byType(CheckboxListTile));
    expect(box.value, isFalse);
  });

  testWidgets('a failed sign-in shows the attempt counter', (tester) async {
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

    // Before any failure there is no meter — it would be noise.
    expect(find.textContaining('Attempt 1 of'), findsNothing);

    await tester.enterText(find.byType(TextField).at(0), 'juandelacruz');
    await tester.enterText(find.byType(TextField).at(1), 'WrongPass1!');

    await http.runWithClient(() async {
      await tester.tap(find.text('Sign in').last);
      await tester.pumpAndSettle();
    }, () => _server(rejectLogin: true));

    expect(find.text('Attempt 1 of 3'), findsOneWidget);
    expect(find.text('2 tries left'), findsOneWidget);
  });

  testWidgets('past the first lock the meter climbs to the next tier',
      (tester) async {
    // The reported bug: six failures kept showing "Attempt 3 of 3 — 0 tries
    // left" because the meter clamped to the first threshold. That reads as
    // "locked" while the account is open. Six failures sit past the 6-failure
    // tier, so the next lock is at nine.
    _surface(tester);
    final sixth = http.Response(
      jsonEncode({
        'success': false,
        'message': 'Invalid username or password.',
        'failed_attempts': 6,
        'max_attempts': 3,
        'lockout_tier': 2,
      }),
      401,
      headers: const {'content-type': 'application/json'},
    );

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
    await tester.enterText(find.byType(TextField).at(0), 'juandelacruz');
    await tester.enterText(find.byType(TextField).at(1), 'WrongPass1!');

    await http.runWithClient(() async {
      await tester.tap(find.text('Sign in').last);
      await tester.pumpAndSettle();
    }, () => MockClient((request) async => sixth));

    // The account is open, so the meter is showing — never a frozen "3 of 3"
    // and never "0 tries left", which would claim it is already locked.
    expect(find.text('Attempt 3 of 3'), findsNothing);
    expect(find.text('0 tries left'), findsNothing);
    expect(find.text('Account locked'), findsNothing);
    expect(find.text('Attempt 6 of 9'), findsOneWidget);
    expect(find.text('3 tries left'), findsOneWidget);
  });

  testWidgets('past the last tier the meter says the lock repeats',
      (tester) async {
    // Twelve failures: the ladder is exhausted, so there is no "of N" target.
    // The row must not grow a pip per failure either.
    _surface(tester);
    final twelfth = http.Response(
      jsonEncode({
        'success': false,
        'message': 'Invalid username or password.',
        'failed_attempts': 12,
        'max_attempts': 3,
        'lockout_tier': 3,
      }),
      401,
      headers: const {'content-type': 'application/json'},
    );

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
    await tester.enterText(find.byType(TextField).at(0), 'juandelacruz');
    await tester.enterText(find.byType(TextField).at(1), 'WrongPass1!');

    await http.runWithClient(() async {
      await tester.tap(find.text('Sign in').last);
      await tester.pumpAndSettle();
    }, () => MockClient((request) async => twelfth));

    expect(find.text('Attempt 12 — longest lock repeats'), findsOneWidget);
    // Never a fraction that claims the account is already locked.
    expect(find.textContaining('12 of'), findsNothing);
    expect(find.text('0 tries left'), findsNothing);
    // One more failure does lock it, so say so with the duration that applies.
    expect(
      find.text('One more failed attempt locks this account for 72 seconds.'),
      findsOneWidget,
    );
    // The pip row stays one segment wide however many failures have piled up;
    // without the clamp it would render a pip per failure and overflow.
    expect(tester.takeException(), isNull);
  });

  testWidgets('a very long streak does not grow the pip row',
      (tester) async {
    // Past the ladder the segment length would otherwise be `failures - 9`,
    // so a hundred failures would render ninety-one pips.
    _surface(tester);
    final many = http.Response(
      jsonEncode({
        'success': false,
        'message': 'Invalid username or password.',
        'failed_attempts': 100,
        'max_attempts': 3,
        'lockout_tier': 3,
      }),
      401,
      headers: const {'content-type': 'application/json'},
    );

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
    await tester.enterText(find.byType(TextField).at(0), 'juandelacruz');
    await tester.enterText(find.byType(TextField).at(1), 'WrongPass1!');

    await http.runWithClient(() async {
      await tester.tap(find.text('Sign in').last);
      await tester.pumpAndSettle();
    }, () => MockClient((request) async => many));

    expect(tester.takeException(), isNull);
    expect(find.text('Attempt 100 — longest lock repeats'), findsOneWidget);
  });

  testWidgets('the third failure shows the lockout panel with a countdown',
      (tester) async {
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

    await tester.enterText(find.byType(TextField).at(0), 'juandelacruz');
    await tester.enterText(find.byType(TextField).at(1), 'WrongPass1!');

    await http.runWithClient(() async {
      await tester.tap(find.text('Sign in').last);
      await tester.pumpAndSettle();
    }, () => _server(lockOut: true));

    expect(find.text('Account locked'), findsOneWidget);
    expect(find.textContaining('s'), findsWidgets);
    // The meter is replaced by the lock panel, not stacked on top of it.
    expect(find.textContaining('tries left'), findsNothing);

    // Handout 8.3: while locked, BOTH the Sign-in button and the register link
    // are disabled — not just the button.
    final signIn = tester.widget<FlowButton>(
      find.ancestor(
        of: find.text('Sign in').last,
        matching: find.byType(FlowButton),
      ),
    );
    expect(signIn.onTap, isNull, reason: 'Sign in must be disabled while locked');
    final registerLink = tester.widget<TextButton>(
      find.ancestor(
        of: find.text('No account yet? Create one', findRichText: true),
        matching: find.byType(TextButton),
      ),
    );
    expect(registerLink.onPressed, isNull,
        reason: 'The register link must be disabled while locked');
  });

  testWidgets('the failure that reaches the limit locks without a 423',
      (tester) async {
    // The server answers the locking attempt with 401 + retry_after (the 423
    // only appears on the *next* try), so this is the real shape on the 5th
    // wrong password.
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

    await tester.enterText(find.byType(TextField).at(0), 'mariasantos');
    await tester.enterText(find.byType(TextField).at(1), 'WrongPass1!');

    await http.runWithClient(() async {
      await tester.tap(find.text('Sign in').last);
      await tester.pumpAndSettle();
    }, () => _server(lockOnLastAttempt: true));

    expect(find.text('Account locked'), findsOneWidget);
    expect(find.textContaining('tries left'), findsNothing);
  });

  testWidgets('every registration step has one field per label',
      (tester) async {
    // Regression: the details step rendered Household Size twice, from a
    // duplicated block. Positional finders (TextField.at(n)) hid it, so this
    // walks each step and asserts no label appears twice.
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      void expectNoDuplicateLabels(String step) {
        // Counted from the widgets themselves: FieldLabel draws RichText, so
        // searching rendered text would miss exactly this class of bug.
        final labels = <String, int>{};
        for (final field in tester.widgetList<AuthField>(
          find.byType(AuthField),
        )) {
          labels[field.label] = (labels[field.label] ?? 0) + 1;
        }
        for (final dropdown in tester.widgetList<AuthDropdown>(
          find.byType(AuthDropdown),
        )) {
          labels[dropdown.label] = (labels[dropdown.label] ?? 0) + 1;
        }
        final duplicates =
            labels.entries.where((entry) => entry.value > 1).toList();
        expect(duplicates, isEmpty,
            reason: 'step "$step" repeats a field label: $duplicates');
      }

      expectNoDuplicateLabels('your name');
      await tester.enterText(find.byType(TextField).at(0), 'Maria');
      await tester.enterText(find.byType(TextField).at(2), 'Santos');
      await tester.enterText(find.byType(TextField).at(3), '1990-05-04');
      await tester.pump();
      await _next(tester);

      expectNoDuplicateLabels('your details');
      expect(find.text('Household Size  optional', findRichText: true),
          findsOneWidget);
    }, () => _server());
  });

  testWidgets('Next refuses an out-of-range count the field already rejects',
      (tester) async {
    // The field's live validator and the Next button have to agree. Before,
    // Next only checked for emptiness, so a red "Household Size: 99" advanced
    // the step and the resident only heard about it on the server.
    _surface(tester);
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
      await _pick(tester, 'PhilHealth ID', index: 1);
      await tester.enterText(find.byType(TextField).at(0), '12-345678901-2');
      await tester.enterText(find.byType(TextField).at(1), '5');
      // Household Size is the second numeric box on this step.
      await tester.enterText(find.byType(TextField).at(2), '99');
      await tester.pump();

      expect(find.text('Household size must be a whole number from 1 to 20.'),
          findsOneWidget);

      await _next(tester);
      // Still on "Your details": the step did not advance past a red field.
      expect(find.text('STEP 2 OF 6'), findsOneWidget);
    }, () => _server());
  });

  testWidgets('a typed under-age or future birthdate is refused on the field',
      (tester) async {
    // The calendar cannot offer either, but the box accepts typing. Before,
    // both looked valid until the server answered.
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'Maria');
      await tester.enterText(find.byType(TextField).at(2), 'Santos');
      final birthBox = find.byType(TextField).at(3);

      final nextYear = DateTime.now().year + 1;
      await tester.enterText(birthBox, '$nextYear-01-01');
      await tester.pump();
      expect(find.text('Birthdate cannot be in the future.'), findsOneWidget);

      // 15 years old: under the registration floor.
      final tooYoung = DateTime.now().year - 15;
      await tester.enterText(birthBox, '$tooYoung-01-01');
      await tester.pump();
      expect(find.text('You must be at least 18 years old to register.'),
          findsOneWidget);

      await _next(tester);
      expect(find.text('STEP 1 OF 6'), findsOneWidget);
    }, () => _server());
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
      // There is no ID Number field: residents do not have barangay numbers.
      expect(find.text('ID Number *', findRichText: true), findsNothing);
      expect(find.text('I already have a barangay number'), findsNothing);
      expect(find.text('First Name *', findRichText: true), findsOneWidget);
      // The rest of the form lives on later steps.
      expect(find.text('Password *', findRichText: true), findsNothing);
      expect(find.text('Government ID Number *', findRichText: true),
          findsNothing);
      expect(find.text('Read the Privacy Notice'), findsNothing);
      expect(find.text('Create account'), findsNothing);
      expect(find.text('Next'), findsOneWidget);
    }, () => _server());
  });

  testWidgets('purok options follow the selected barangay', (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      // Walk to step 3 without filling the details it does not need here.
      await tester.enterText(find.byType(TextField).at(0), 'Maria');
      await tester.enterText(find.byType(TextField).at(2), 'Santos');
      await tester.enterText(find.byType(TextField).at(3), '1990-05-04');
      await tester.pump();
      await _next(tester);
      await _pick(tester, 'Single');
      await _pick(tester, 'PhilHealth ID', index: 1);
      await tester.enterText(find.byType(TextField).at(0), '12-345678901-2');
      await tester.enterText(find.byType(TextField).at(1), '5');
      await _next(tester);

      // La Union's directory entry says 12, so the picker shows Purok 12 and
      // stops there instead of the generic seven.
      await tester.tap(find.byType(DropdownButtonFormField<String>).at(1));
      await tester.pumpAndSettle();
      expect(find.text('Purok 12'), findsWidgets);
      expect(find.text('Purok 13'), findsNothing);
    }, () => _server());
  });

  testWidgets('a lowercase name is refused with the handout message',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'juan');
      await tester.enterText(find.byType(TextField).at(2), 'delarmente');
      await tester.pump();

      await _next(tester);

      expect(
        find.text('First letter of your name must be capital.'),
        findsNWidgets(2),
      );
      // The step is not left, and nothing was silently rewritten.
      expect(find.text('STEP 1 OF 6'), findsOneWidget);
      expect(find.text('juan'), findsOneWidget);
      expect(find.text('Delarmente'), findsNothing);
    }, () => _server());
  });

  testWidgets('Name Extension "Other" reveals a box and sends what was typed',
      (tester) async {
    _surface(tester);
    final captured = <String, dynamic>{};
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      // No free-text box until "Other" is chosen.
      expect(find.text('For example III, IV or IX'), findsNothing);
      await _pick(tester, 'Other');
      expect(find.text('For example III, IV or IX'), findsOneWidget);

      // Fill the rest and submit; the typed suffix must reach the payload.
      await tester.enterText(find.byType(TextField).at(0), 'Maria');
      await tester.enterText(find.byType(TextField).at(2), 'Santos');
      await tester.enterText(find.byType(TextField).at(3), 'III');
      await tester.enterText(find.byType(TextField).at(4), '1990-05-04');
      await tester.pump();
      await _next(tester);

      await _pick(tester, 'Single');
      await _pick(tester, 'PhilHealth ID', index: 1);
      await tester.enterText(find.byType(TextField).at(0), '12-345678901-2');
      await tester.enterText(find.byType(TextField).at(1), '5');
      await _next(tester);

      await tester.enterText(find.byType(TextField).at(0), '12 Mabini St');
      await _pick(tester, 'Purok 1', index: 1);
      await tester.enterText(find.byType(TextField).at(1), '8600');
      await _next(tester);

      await tester.enterText(find.byType(TextField).at(0), 'maria@example.com');
      await tester.enterText(find.byType(TextField).at(1), '09171234567');
      await tester.enterText(find.byType(TextField).at(2), 'mariasantos');
      await tester.enterText(find.byType(TextField).at(3), 'Resident123!');
      await tester.enterText(find.byType(TextField).at(4), 'Resident123!');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      await _next(tester);

      await tester.enterText(find.byType(TextField).at(0), 'Mrs Cruz');
      await tester.enterText(find.byType(TextField).at(1), 'Bahay Kubo');
      await tester.enterText(find.byType(TextField).at(2), 'Adobo');
      await _next(tester);

      expect(find.text('STEP 6 OF 6'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('consent-checkbox')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(captured['name_extension'], 'III');
    }, () => _server(capture: captured));
  });

  testWidgets('a listed Name Extension sends that value, not "Other"',
      (tester) async {
    _surface(tester);
    final captured = <String, dynamic>{};
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      await _pick(tester, 'Jr.');
      expect(find.text('For example III, IV or IX'), findsNothing);

      await tester.enterText(find.byType(TextField).at(0), 'Maria');
      await tester.enterText(find.byType(TextField).at(2), 'Santos');
      await tester.enterText(find.byType(TextField).at(3), '1990-05-04');
      await tester.pump();
      await _next(tester);

      await _pick(tester, 'Single');
      await _pick(tester, 'PhilHealth ID', index: 1);
      await tester.enterText(find.byType(TextField).at(0), '12-345678901-2');
      await tester.enterText(find.byType(TextField).at(1), '5');
      await _next(tester);

      await tester.enterText(find.byType(TextField).at(0), '12 Mabini St');
      await _pick(tester, 'Purok 1', index: 1);
      await tester.enterText(find.byType(TextField).at(1), '8600');
      await _next(tester);

      await tester.enterText(find.byType(TextField).at(0), 'maria@example.com');
      await tester.enterText(find.byType(TextField).at(1), '09171234567');
      await tester.enterText(find.byType(TextField).at(2), 'mariasantos');
      await tester.enterText(find.byType(TextField).at(3), 'Resident123!');
      await tester.enterText(find.byType(TextField).at(4), 'Resident123!');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      await _next(tester);

      await tester.enterText(find.byType(TextField).at(0), 'Mrs Cruz');
      await tester.enterText(find.byType(TextField).at(1), 'Bahay Kubo');
      await tester.enterText(find.byType(TextField).at(2), 'Adobo');
      await _next(tester);

      await tester.tap(find.byKey(const ValueKey('consent-checkbox')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(captured['name_extension'], 'Jr.');
    }, () => _server(capture: captured));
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
      // The message lives on the field itself; there is no summary card above
      // the button repeating it.
      expect(find.text('Please check the highlighted fields.'), findsNothing);
      // Nothing was cleared by the failed attempt.
      expect(find.text('Next'), findsOneWidget);
    }, () => _server());
  });

  testWidgets('a required field turns red and explains itself while typing',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      // Typing marks the field as interacted, so the live rule speaks up
      // without waiting for Next.
      await tester.enterText(find.byType(TextField).at(0), 'j');
      await tester.pump();

      final field = tester.widget<TextField>(find.byType(TextField).at(0));
      // The invalid outline is explicit: the theme's default border is
      // BorderSide.none, so a bare errorBorder would draw nothing.
      expect(field.decoration?.errorBorder, isNotNull);
      // TextFormField folds the validator's message into the decoration, so
      // it renders under the field itself rather than in a summary card.
      expect(field.decoration?.errorText,
          'First letter of your name must be capital.');
      expect(find.text('First Name is required.'), findsNothing,
          reason: '"j" is filled in, so only the capital rule applies');
      expect(find.text('First letter of your name must be capital.'),
          findsOneWidget);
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

      // The age is derived, never asked for: Age is the only read-only field
      // on this step, and it carries the calculated value.
      final ageField = tester.widget<TextField>(
        find.byWidgetPredicate(
          (w) => w is TextField && w.readOnly,
          description: 'the read-only Age field',
        ),
      );
      expect(ageField.controller!.text, isNotEmpty);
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
      expect(
        find.textContaining('Cabadbaran City, Agusan Del Norte'),
        findsOneWidget,
      );
      expect(find.textContaining('•••• 9012'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('consent-checkbox')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(captured['first_name'], 'Maria');
      expect(captured['family_name'], 'Santos');
      expect(captured['birthdate'], '1990-05-04');
      expect(captured['civil_status'], 'Single');
      expect(captured['government_id_type'], 'philhealth');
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

  testWidgets('hyphenated barangay names survive the address cleanup',
      (tester) async {
    _surface(tester);
    final captured = <String, dynamic>{};
    final bayAng = <String, dynamic>{
      'id': 5,
      'name': 'Bay-ang',
      'slug': 'bay-ang-cabadbaran',
      'city_municipality': 'Cabadbaran City',
      'province': 'Agusan del Norte',
      'accepting_registrations': true,
      'purok_count': 8,
    };
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      await _fillRegistration(tester);
      await tester.tap(find.byKey(const ValueKey('consent-checkbox')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      // "Bay-ang" must not be flattened to "Bay ang" (which the server
      // rejects as not Title Case), and the official lowercase "del" in the
      // province must survive too.
      expect(captured['barangay_name'], 'Bay-ang');
      expect(captured['province'], 'Agusan del Norte');
    }, () => _server(capture: captured, barangays: [bayAng]));
  });

  testWidgets('a server field error reopens the step that owns the field',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      await _fillRegistration(tester);
      await tester.tap(find.byKey(const ValueKey('consent-checkbox')));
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
      await _pick(tester, 'PhilHealth ID', index: 1);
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

  testWidgets('untouched fields on a new step do not turn red on their own',
      (tester) async {
    _surface(tester);
    final server = _server(barangays: [_barangay]);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      // Step 1 — name.
      await tester.enterText(find.byType(TextField).at(0), 'Maria');
      await tester.enterText(find.byType(TextField).at(2), 'Santos');
      await tester.enterText(find.byType(TextField).at(3), '1990-05-04');
      await tester.pump();
      await _next(tester);

      // Step 2 — details. "Years of Residency" is left untouched, but the
      // birthdate field it inherits the slot of was filled on step 1.
      await _pick(tester, 'Single');
      await _pick(tester, 'PhilHealth ID', index: 1);
      await tester.enterText(find.byType(TextField).at(0), '12-345678901-2');
      await tester.pumpAndSettle();

      // Nothing was submitted, so no field may claim to be invalid.
      expect(find.text('Years of Residency is required.'), findsNothing);
      expect(find.text('Household size must be a whole number from 1 to 20.'),
          findsNothing);
    }, () => server);
  });

  testWidgets('untouched security questions do not turn red on their own',
      (tester) async {
    _surface(tester);
    final server = _server(barangays: [_barangay]);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_registerScreen(session));
      await tester.pumpAndSettle();

      // Walk to the questions step, answering each step as it comes.
      await tester.enterText(find.byType(TextField).at(0), 'Maria');
      await tester.enterText(find.byType(TextField).at(2), 'Santos');
      await tester.enterText(find.byType(TextField).at(3), '1990-05-04');
      await tester.pump();
      await _next(tester);
      await _pick(tester, 'Single');
      await _pick(tester, 'PhilHealth ID', index: 1);
      await tester.enterText(find.byType(TextField).at(0), '12-345678901-2');
      await tester.enterText(find.byType(TextField).at(1), '5');
      await _next(tester);
      await tester.enterText(find.byType(TextField).at(0), '12 Mabini St');
      await _pick(tester, 'Purok 1', index: 1);
      await tester.enterText(find.byType(TextField).at(1), '8600');
      await _next(tester);
      await tester.enterText(find.byType(TextField).at(0), 'maria@example.com');
      await tester.enterText(find.byType(TextField).at(1), '09171234567');
      await tester.enterText(find.byType(TextField).at(2), 'mariasantos');
      await tester.enterText(find.byType(TextField).at(3), 'Resident123!');
      await tester.enterText(find.byType(TextField).at(4), 'Resident123!');
      await tester.pump(const Duration(milliseconds: 700));
      await tester.pumpAndSettle();
      await _next(tester);

      // Land on the questions step with every answer untouched: the account
      // step's filled password field used to hand its "typed here" state to
      // the first question.
      expect(find.text('Answer is required.'), findsNothing);
    }, () => server);
  });

  testWidgets('the new password step does not inherit the OTP box state',
      (tester) async {
    // The desktop layout, which is where the question picker's ink assertion
    // used to fire. It stays wide on purpose: this test proves both the
    // inheritance fix and the ListTile fix at once.
    tester.view.physicalSize = const Size(1100, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final base = SecureConfig.defaults();
    final server = MockClient((request) async {
      const json = {'content-type': 'application/json'};
      if (request.url.path == '/api/secure/forgot/start') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'questions': [
                {'key': 3, 'text': 'Who was your favorite teacher?'},
                {'key': 6, 'text': 'What was your first song?'},
                {'key': 8, 'text': 'What dish did you cook first?'},
              ],
            },
          }),
          200,
          headers: json,
        );
      }
      if (request.url.path == '/api/secure/forgot/answer') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'challenge': 'challenge-1',
              'purpose': 'forgot',
              'email': 'maria@example.com',
              'expires_in_minutes': 5,
              'resend_after_seconds': 60,
            },
          }),
          200,
          headers: json,
        );
      }
      if (request.url.path == '/api/secure/forgot/verify-otp') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {
              'reset_token': 'reset-1',
              'username': 'mariasantos',
              'expires_in_minutes': 10,
            },
          }),
          200,
          headers: json,
        );
      }
      return http.Response('{}', 404);
    });

    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTokens.theme(),
          home: ForgotPasswordScreen(session: session, config: base),
        ),
      );
      await tester.pumpAndSettle();

      // Step 1 — username.
      await tester.enterText(find.byType(TextField).at(0), 'mariasantos');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Step 2 — pick a question and answer it.
      await tester.tap(find.text(
          'Q3. Who was your favorite teacher?'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'Mrs Cruz');
      await tester.enterText(find.byType(TextField).at(1), 'Mrs Cruz');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      // Step 3 — OTP, typed so its field counts as interacted.
      await tester.enterText(find.byType(TextField).at(0), '123456');
      await tester.pump();
      await tester.tap(find.text('Verify'));
      await tester.pumpAndSettle();

      // Step 4 — the new password box must not inherit the OTP box's state.
      expect(find.text('Password is required.'), findsNothing);
      // And no ListTile ink assertion fired anywhere on the way through the
      // question picker at desktop width.
      expect(tester.takeException(), isNull);
    }, () => server);
  });
}
