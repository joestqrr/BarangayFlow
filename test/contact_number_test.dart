// UI phase 10 step 1: the resident's contact number is a number the barangay
// office has to be able to text.
//
// Before this, both entry points sent `contact.text.trim()` verbatim, so `abc`
// and `0917` were stored as typed (the field hint "09xx xxx xxxx" promised a
// format nothing enforced) and no one could be reached when a document was
// ready. Registration and the profile dialog now share one rule and send the
// canonical `09XXXXXXXXX` form; these tests assert what reaches the client.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/api/contact_number.dart';
import 'package:barangay_flow/api/fetch_cache.dart';
import 'package:barangay_flow/screens/resident/auth_screens.dart';
import 'package:barangay_flow/screens/resident/resident_lists.dart';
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
  'province': 'Agusan del Norte',
  'psgc_code': '160203018',
  'accepting_registrations': true,
};

Map<String, dynamic> _user({String contact = '09467652023'}) => {
      'id': 7,
      'email': 'maria.santos@example.com',
      'role': 'resident',
      'is_active': true,
      'permissions': <String>[],
      'barangay': {'id': 3, 'name': 'La Union', 'slug': 'la-union'},
      'profile': {
        'full_name': 'Maria Santos',
        'address': 'Doña Rosario',
        'contact_number': contact,
      },
    };

/// Captures the JSON bodies the screens actually send.
class _Recorder {
  Map<String, dynamic>? registerBody;
  Map<String, dynamic>? profileBody;
}

MockClient _server(_Recorder recorder) {
  return MockClient((request) async {
    const json = {'content-type': 'application/json'};
    if (request.url.path == '/api/barangays') {
      return http.Response(
          jsonEncode({
            'success': true,
            'message': 'ok',
            'data': [_barangay],
          }),
          200,
          headers: json);
    }
    if (request.url.path == '/api/auth/register') {
      recorder.registerBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'success': true,
          'message': 'Registered',
          'data': {'token': 'fake-token', 'user': _user()},
        }),
        201,
        headers: json,
      );
    }
    if (request.url.path == '/api/auth/me') {
      recorder.profileBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({'success': true, 'message': 'ok', 'data': _user()}),
        200,
        headers: json,
      );
    }
    return http.Response('{}', 404);
  });
}

/// Runs [body] inside the mock client's zone: `ApiClient` calls the top-level
/// `http` helpers, and `AuthSession.authed()` builds a fresh client.
void _mockTest(
  String description,
  Future<void> Function(WidgetTester tester, _Recorder recorder) body,
) {
  testWidgets(description, (tester) async {
    final recorder = _Recorder();
    final client = _server(recorder);
    await http.runWithClient(() => body(tester, recorder), () => client);
  });
}

AuthSession _session() =>
    AuthSession(api: ApiClient(baseUrl: 'http://test.local'));

void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpRegister(WidgetTester tester) async {
  _useTallSurface(tester);
  await tester.pumpWidget(MaterialApp(
    theme: AppTokens.theme(),
    home: Scaffold(body: RegisterScreen(session: _session(), onSwitch: () {})),
  ));
  await tester.pumpAndSettle();
}

/// The registration form, filled far enough to reach the API: every required
/// field, a barangay (defaulted), consent ticked and [contactNumber] typed.
Future<void> _fillRegisterForm(WidgetTester tester, String contactNumber) async {
  await tester.enterText(find.byType(TextField).at(0), 'Ana Reyes');
  await tester.enterText(find.byType(TextField).at(1), 'ana@example.com');
  await tester.enterText(find.byType(TextField).at(2), 'Password123');
  await tester.enterText(find.byType(TextField).at(3), '1 Test St.');
  // Contact sits after Address (the barangay picker is not a TextField).
  await tester.enterText(find.byType(TextField).at(4), contactNumber);
  await tester.tap(find.byType(Checkbox));
  await tester.pumpAndSettle();
}

Future<void> _submitRegistration(WidgetTester tester) async {
  await tester.tap(find.text('Create account'));
  await tester.pumpAndSettle();
}

/// The profile screen, with a signed-in resident whose stored number is
/// [contact].
Future<void> _pumpProfile(WidgetTester tester, {String contact = '09467652023'}) async {
  _useTallSurface(tester);
  SharedPreferences.setMockInitialValues({
    'bf_token': 'test-token',
    'bf_user': jsonEncode(_user(contact: contact)),
  });
  final session = _session();
  await session.load();
  await tester.pumpWidget(MaterialApp(
    theme: AppTokens.theme(),
    home: Scaffold(
      body: ProfileScreen(session: session, onNavigate: (_, {docId, requestId, refNo, draftId}) {}),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _openProfileDialog(WidgetTester tester) async {
  await tester.tap(find.text('Edit profile'));
  await tester.pumpAndSettle();
}

Future<void> _saveProfileDialog(WidgetTester tester) async {
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    clearApiCache();
  });

  group('the shared rule', () {
    test('accepts the three shapes people type and normalizes them', () {
      expect(ContactNumber.normalize('09175551234'), '09175551234');
      expect(ContactNumber.normalize('+639175551234'), '09175551234');
      expect(ContactNumber.normalize('639175551234'), '09175551234');
      expect(ContactNumber.normalize('+63 917 555 1234'), '09175551234');
      expect(ContactNumber.normalize('0917-555-1234'), '09175551234');
      expect(ContactNumber.normalize('  0917 555 1234  '), '09175551234');
    });

    test('rejects text and short numbers', () {
      expect(ContactNumber.normalize('abc'), isNull);
      expect(ContactNumber.normalize('0917'), isNull);
      expect(ContactNumber.normalize('0917555123'), isNull);
      expect(ContactNumber.normalize('091755512345'), isNull);
      expect(ContactNumber.normalize('09xx xxx xxxx'), isNull);
    });

    test('treats blank as absent, not invalid', () {
      // The field is optional; only a filled-in value has to be usable.
      expect(ContactNumber.normalize(''), '');
      expect(ContactNumber.normalize('   '), '');
      expect(ContactNumber.isValid(''), isTrue);
      expect(ContactNumber.isValid('abc'), isFalse);
    });
  });

  group('registration', () {
    _mockTest('rejects text and a half-typed number without calling the API',
        (tester, recorder) async {
      await _pumpRegister(tester);
      await _fillRegisterForm(tester, 'abc');

      await _submitRegistration(tester);
      expect(find.text(ContactNumber.error), findsOneWidget);
      expect(recorder.registerBody, isNull,
          reason: 'an unusable number must not be stored');

      // A short number is the same failure: the field promised there was a
      // rule, so 0917 cannot slip through either.
      await tester.enterText(find.byType(TextField).at(4), '0917');
      await _submitRegistration(tester);
      expect(find.text(ContactNumber.error), findsOneWidget);
      expect(recorder.registerBody, isNull);
    });

    _mockTest('normalizes a +63 number before it is sent',
        (tester, recorder) async {
      await _pumpRegister(tester);
      await _fillRegisterForm(tester, '+63 917 555 1234');

      await _submitRegistration(tester);
      expect(find.text(ContactNumber.error), findsNothing);
      expect(recorder.registerBody, isNotNull);
      expect(recorder.registerBody!['contact_number'], '09175551234');
    });

    _mockTest('leaves the optional field empty when nothing is typed',
        (tester, recorder) async {
      await _pumpRegister(tester);
      await _fillRegisterForm(tester, '');

      await _submitRegistration(tester);
      expect(find.text(ContactNumber.error), findsNothing);
      expect(recorder.registerBody, isNotNull);
      expect(recorder.registerBody!.containsKey('contact_number'), isFalse);
    });
  });

  group('profile dialog', () {
    _mockTest('rejects the same input registration rejects',
        (tester, recorder) async {
      await _pumpProfile(tester);
      await _openProfileDialog(tester);

      // The dialog's fields, in order: name, address, contact, purok,
      // birthdate.
      await tester.enterText(find.byType(TextField).at(2), '0917');
      await _saveProfileDialog(tester);

      expect(find.text(ContactNumber.error), findsOneWidget);
      expect(find.text('Save'), findsOneWidget,
          reason: 'the dialog stays open so the number can be fixed');
      expect(recorder.profileBody, isNull);

      await tester.enterText(find.byType(TextField).at(2), 'abc');
      await _saveProfileDialog(tester);
      expect(recorder.profileBody, isNull);
    });

    _mockTest('sends the normalized number it accepted',
        (tester, recorder) async {
      await _pumpProfile(tester);
      await _openProfileDialog(tester);

      await tester.enterText(find.byType(TextField).at(2), '0917-555-1234');
      await _saveProfileDialog(tester);

      expect(recorder.profileBody, isNotNull);
      expect(recorder.profileBody!['contact_number'], '09175551234');
    });
  });
}