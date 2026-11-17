// The government ID field follows the ID kind: the label, the placeholder and
// the auto-hyphenation all come from the server's catalogue. A resident with a
// senior citizen ID must never be shown a 16-digit mask.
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

/// One accepting barangay with the city/province already filled in, so the
/// address step is not the thing under test.
MockClient _server() => MockClient((request) async {
      if (request.url.path == '/api/barangays') {
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [
              {
                'id': 3,
                'name': 'La Union',
                'slug': 'la-union-cabadbaran',
                'accepting_registrations': true,
                'city_municipality': 'Cabadbaran City',
                'province': 'Agusan Del Norte',
              },
            ],
          }),
          200,
          headers: const {'content-type': 'application/json'},
        );
      }
      return http.Response('{}', 404);
    });

void _surface(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget _screen(AuthSession session) => MaterialApp(
      theme: AppTokens.theme(),
      home: Scaffold(
        body: SecureRegisterScreen(
          session: session,
          config: SecureConfig.defaults(),
          onSwitch: () {},
        ),
      ),
    );

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.text('Next'));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String option, {int index = 0}) async {
  await tester.tap(find.byType(DropdownButtonFormField<String>).at(index));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

/// Fills step 1 and lands on step 2 ("Your details").
Future<void> _toDetailsStep(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).at(0), 'Maria');
  await tester.enterText(find.byType(TextField).at(2), 'Santos');
  await tester.enterText(find.byType(TextField).at(3), '1990-05-04');
  await tester.pump();
  await _next(tester);
  expect(find.text('STEP 2 OF 6'), findsOneWidget);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the number field waits for the ID kind, then takes its shape',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_screen(session));
      await tester.pumpAndSettle();
      await _toDetailsStep(tester);

      // No kind chosen: no number field, and the reason is stated.
      expect(find.textContaining('Pick the kind of ID first'), findsOneWidget);
      expect(find.text('Government ID Type *', findRichText: true),
          findsOneWidget);

      await _pick(tester, 'PhilSys / National ID', index: 1);
      expect(find.text('PhilSys Card Number *', findRichText: true),
          findsOneWidget);
      expect(find.text('0000-0000-0000-0000'), findsOneWidget);

      // Typed without hyphens; the formatter inserts the issuer's groups.
      await tester.enterText(
          find.byType(TextField).at(0), '1234567890123456');
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField).at(0));
      expect(field.controller!.text, '1234-5678-9012-3456');
    }, () => _server());
  });

  testWidgets('a number of the wrong shape is named, not just rejected',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_screen(session));
      await tester.pumpAndSettle();
      await _toDetailsStep(tester);

      await _pick(tester, 'Single');
      await _pick(tester, 'PhilSys / National ID', index: 1);
      // A PhilHealth-shaped number under a PhilSys card.
      await tester.enterText(find.byType(TextField).at(0), '121234567891');
      await _next(tester);

      expect(find.text('STEP 2 OF 6'), findsOneWidget);
      expect(
        find.text('PhilSys Card Number must look like 0000-0000-0000-0000.'),
        findsOneWidget,
      );
    }, () => _server());
  });

  testWidgets('switching the kind drops a number that no longer fits',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_screen(session));
      await tester.pumpAndSettle();
      await _toDetailsStep(tester);

      await _pick(tester, 'PhilHealth ID', index: 1);
      await tester.enterText(find.byType(TextField).at(0), '121234567891');
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
          '12-123456789-1');

      // PhilHealth 2-9-1 cannot be a PhilSys 4-4-4-4, so it is cleared.
      await _pick(tester, 'PhilSys / National ID', index: 1);
      expect(tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
          isEmpty);

      // A senior citizen ID accepts the same text it was printed in.
      await _pick(tester, 'Senior Citizen ID', index: 1);
      await tester.enterText(find.byType(TextField).at(0), 'SC-2024-00123');
      expect(tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
          'SC-2024-00123');
    }, () => _server());
  });

  testWidgets('an LTO number is stored in capitals as it is typed',
      (tester) async {
    _surface(tester);
    await http.runWithClient(() async {
      final session = AuthSession(api: ApiClient(baseUrl: 'http://test.local'));
      await tester.pumpWidget(_screen(session));
      await tester.pumpAndSettle();
      await _toDetailsStep(tester);

      await _pick(tester, "Driver's License (LTO)", index: 1);
      await tester.enterText(find.byType(TextField).at(0), 'n01-23-456789');
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
          'N01-23-456789');
    }, () => _server());
  });
}
