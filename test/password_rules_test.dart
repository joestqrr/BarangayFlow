// Password rules: the checklist under the field, the field's own validator and
// the server's acceptance rule must describe the same policy.
import 'package:barangay_flow/screens/resident/secure_auth_widgets.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PasswordRules.error', () {
    String? error(String password) =>
        PasswordRules.of(password, 10).error;

    test('accepts a password with all four classes', () {
      expect(error('Resident1!'), isNull);
    });

    test('names the single missing class', () {
      // Missing the symbol.
      expect(error('Resident123'), 'Add a special character.');
      // Missing the number.
      expect(error('ResidentPass!'), 'Add a number.');
      // Missing uppercase.
      expect(error('resident1!'), 'Add an uppercase letter.');
    });

    test('lists every missing class, not just the first', () {
      expect(
        error('lowercaseonly'),
        'Add an uppercase letter, a number and a special character.',
      );
    });

    test('length wins over the character classes', () {
      // Short but with every class: the actionable problem is the length.
      expect(error('Ab1!'), 'Password must be at least 10 characters.');
    });

    test('empty is "required", not a missing class', () {
      expect(error(''), 'Password is required.');
    });

    test('a digit is not a symbol, and a symbol is not a digit', () {
      final numeric = PasswordRules.of('Pa55word', 10);
      expect(numeric.hasSymbol, isFalse);
      expect(numeric.hasDigit, isTrue);
      expect(PasswordRules.of('Pa\$5word', 10).hasSymbol, isTrue);
    });

    test('an accented letter is a letter, not a symbol', () {
      // The server counts "ü" as alphanumeric, so a password relying on it as
      // its "symbol" is rejected. An ASCII-only regex used to call it a symbol
      // here and tick the rule, which is exactly the mismatch this guards.
      final accented = PasswordRules.of('Passw0rdüü', 10);
      expect(accented.hasSymbol, isFalse);
      expect(accented.error, 'Add a special character.');
      // Adding a real symbol satisfies it.
      expect(PasswordRules.of('Passw0rdü!', 10).error, isNull);
    });

    test('an accented uppercase letter counts as uppercase', () {
      expect(PasswordRules.of('Épassw0rd!', 10).hasUpper, isTrue);
    });

    test('length counts code points, as the server does', () {
      // One emoji is ONE character to Python's len() but two UTF-16 units to
      // Dart's String.length. This must read as 9 characters, not 10.
      expect(PasswordRules.of('Abcdefg1🔒', 10).length, 9);
      expect(PasswordRules.of('Abcdefg1🔒', 10).error,
          'Password must be at least 10 characters.');
    });
  });

  testWidgets('the checklist ticks rules as they are met', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTokens.theme(),
        home: Scaffold(
          body: PasswordRequirementList(
            password: 'lowercaseonly',
            minLength: 10,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // All five rules are named, so nothing is left for the resident to guess.
    expect(find.text('At least 10 characters'), findsOneWidget);
    expect(find.text('One uppercase letter (A–Z)'), findsOneWidget);
    expect(find.text('One lowercase letter (a–z)'), findsOneWidget);
    expect(find.text('One number (0–9)'), findsOneWidget);
    expect(find.text('One special character (!@#\$…)'), findsOneWidget);

    // Only length and lowercase are met.
    expect(find.byIcon(Icons.check_circle), findsNWidgets(2));
    expect(find.byIcon(Icons.circle_outlined), findsNWidgets(3));
  });

  testWidgets('a satisfying password ticks every rule', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTokens.theme(),
        home: Scaffold(
          body: PasswordRequirementList(password: 'Resident1!', minLength: 10),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.check_circle), findsNWidgets(5));
    expect(find.byIcon(Icons.circle_outlined), findsNothing);
  });
}
