// Phase A: the signup screen must load the public barangay directory, offer
// only the barangays that accept registrations, and send the chosen
// `barangay_id`. Everything here is fictional and served from a mock client;
// no real server is involved.
import 'dart:convert';

import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/screens/resident/auth_screens.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _directory = {
  'success': true,
  'message': 'ok',
  'data': [
    {
      'id': 3,
      'name': 'La Union',
      'slug': 'la-union-cabadbaran',
      'city_municipality': 'Cabadbaran City',
      'province': 'Agusan del Norte',
      'psgc_code': '160203018',
      'accepting_registrations': true,
    },
    {
      'id': 1,
      'name': 'Poblacion 9',
      'slug': 'poblacion-9-cabadbaran',
      'city_municipality': 'Cabadbaran City',
      'province': 'Agusan del Norte',
      'psgc_code': '160203032',
      'accepting_registrations': true,
    },
    {
      'id': 2,
      'name': 'Bayabas',
      'slug': 'bayabas-cabadbaran',
      'city_municipality': 'Cabadbaran City',
      'province': 'Agusan del Norte',
      'psgc_code': '160203004',
      'accepting_registrations': false,
    },
  ],
};

/// Captures the JSON body of the last `POST /api/auth/register`.
class _Recorder {
  Map<String, dynamic>? registerBody;
}

MockClient _server(_Recorder recorder, Map<String, dynamic> directory) {
  return MockClient((request) async {
    const json = {'content-type': 'application/json'};
    if (request.url.path == '/api/barangays') {
      return http.Response(jsonEncode(directory), 200, headers: json);
    }
    if (request.url.path == '/api/auth/register') {
      recorder.registerBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'success': true,
          'message': 'Registered',
          'data': {
            'token': 'fake-token',
            'user': {
              'id': 7,
              'email': 'ana@example.com',
              'role': 'resident',
              'is_active': true,
              'permissions': <String>[],
              'barangay': {'id': 3, 'name': 'La Union', 'slug': 'la-union'},
            },
          },
        }),
        201,
        headers: json,
      );
    }
    return http.Response('{}', 404);
  });
}

/// A phone-sized surface tall enough for the whole signup form, so taps do
/// not land off-screen.
void _useTallSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Runs the whole test body inside the mock client's zone.
///
/// The zone has to stay active while the form is tapped, because `ApiClient`
/// calls the top-level `http.get`/`http.post` helpers.
void _mockTest(
  String description,
  Future<void> Function(WidgetTester tester, _Recorder recorder) body, {
  Map<String, dynamic> directory = _directory,
}) {
  testWidgets(description, (tester) async {
    final recorder = _Recorder();
    final client = _server(recorder, directory);
    await http.runWithClient(() => body(tester, recorder), () => client);
  });
}

Future<void> _pumpRegister(WidgetTester tester) async {
  _useTallSurface(tester);
  final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
  await tester.pumpWidget(MaterialApp(
    theme: AppTokens.theme(),
    home: Scaffold(
      body: RegisterScreen(session: session, onSwitch: () {}),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _fillForm(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).at(0), 'Ana Reyes');
  await tester.enterText(find.byType(TextField).at(1), 'ana@example.com');
  await tester.enterText(find.byType(TextField).at(2), 'Password123');
  await tester.enterText(find.byType(TextField).at(3), '1 Test St.');
}

void main() {
  // The real plugin is absent in a widget test.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  _mockTest('signup lists only barangays that accept registrations',
      (tester, recorder) async {
    await _pumpRegister(tester);

    expect(find.text('Barangay'), findsOneWidget);
    // The closed barangay is never offered.
    expect(find.text('Bayabas'), findsNothing);
    // Its existence is disclosed only as a count.
    expect(
      find.text('1 more barangay in Cabadbaran City is not open yet.'),
      findsOneWidget,
    );

    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    expect(find.text('La Union'), findsWidgets);
    expect(find.text('Poblacion 9'), findsWidgets);
    expect(find.text('Bayabas'), findsNothing);

    // The menu exposes exactly the two open barangays.
    final values = tester
        .widgetList<DropdownMenuItem<int>>(find.byType(DropdownMenuItem<int>))
        .map((i) => i.value)
        .toSet();
    expect(values, {3, 1});
  });

  _mockTest('signup sends the selected barangay id', (tester, recorder) async {
    await _pumpRegister(tester);
    await _fillForm(tester);
    // Phase D: registration now records consent, so the box must be ticked.
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();

    // Defaults to the first open barangay alphabetically (La Union, id 3).
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(recorder.registerBody, isNotNull);
    expect(recorder.registerBody!['barangay_id'], 3);
    expect(recorder.registerBody!['email'], 'ana@example.com');
    expect(recorder.registerBody!['full_name'], 'Ana Reyes');
    // The consent version travels with the account, not into a log line.
    expect(recorder.registerBody!['consent_version'], isNotEmpty);

    // Choosing another barangay changes what is sent.
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Poblacion 9').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(recorder.registerBody!['barangay_id'], 1);
  });

  _mockTest(
    'barangay is required before an account is created',
    (tester, recorder) async {
      await _pumpRegister(tester);

      expect(find.byType(DropdownButtonFormField<int>), findsNothing);
      expect(
        find.text('No barangay is accepting registrations yet. '
            'Please check back soon.'),
        findsOneWidget,
      );

      await _fillForm(tester);
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Select your barangay.'), findsOneWidget);
      expect(recorder.registerBody, isNull);
    },
    // A city where nothing is open yet.
    directory: {
      'success': true,
      'data': [
        {
          'id': 2,
          'name': 'Bayabas',
          'slug': 'bayabas-cabadbaran',
          'city_municipality': 'Cabadbaran City',
          'province': 'Agusan del Norte',
          'psgc_code': '160203004',
          'accepting_registrations': false,
        },
      ],
    },
  );
}
