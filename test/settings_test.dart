// Settings: the Profile entry point, the text-size control, and the root
// text scaler that actually applies it.
import 'dart:convert';

import 'package:barangay_flow/api/auth_session.dart';
import 'package:barangay_flow/screens/resident/resident_lists.dart';
import 'package:barangay_flow/screens/resident/settings_screen.dart';
import 'package:barangay_flow/theme/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A signed-in resident session, built the same way the app builds it.
Future<AuthSession> _residentSession() async {
  SharedPreferences.setMockInitialValues({
    'bf_token': 'test-token',
    'bf_user': jsonEncode({
      'email': 'maria.santos@example.com',
      'role': 'resident',
      'profile': {
        'full_name': 'Maria Santos',
        'address': 'Doña Rosario',
        'contact_number': '09467652023',
      },
    }),
  });
  final session = AuthSession();
  await session.load();
  return session;
}

Widget _wrap(AppSettings settings, Widget child, {double systemScale = 1.0}) {
  return AppSettingsScope(
    settings: settings,
    child: MaterialApp(
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(systemScale)),
          child: Scaffold(body: child),
        ),
      ),
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Profile lists Settings above Log out', (tester) async {
    final session = await _residentSession();
    String? navigated;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ProfileScreen(
          session: session,
          onNavigate: (view,
              {int? docId, int? requestId, String? refNo, String? draftId}) {
            navigated = view;
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Log out'), findsOneWidget);
    // Above it, as designed — the two share one card.
    expect(
      tester.getTopLeft(find.text('Settings')).dy,
      lessThan(tester.getTopLeft(find.text('Log out')).dy),
    );

    await tester.tap(find.text('Settings'));
    await tester.pump();
    expect(navigated, 'settings');
  });

  testWidgets('the whole settings row is tappable, not just its label',
      (tester) async {
    final session = await _residentSession();
    String? navigated;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ProfileScreen(
          session: session,
          onNavigate: (view,
              {int? docId, int? requestId, String? refNo, String? draftId}) {
            navigated = view;
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final row = find
        .ancestor(of: find.text('Settings'), matching: find.byType(Row))
        .first;
    final rect = tester.getRect(row);

    // Empty middle of the row, well away from the label and the chevron.
    await tester.tapAt(Offset(rect.center.dx, rect.center.dy));
    await tester.pump();
    expect(navigated, 'settings');

    // Gap just left of the chevron.
    navigated = null;
    await tester.tapAt(Offset(rect.right - 80, rect.center.dy));
    await tester.pump();
    expect(navigated, 'settings');
  });

  testWidgets('text size steps apply and persist', (tester) async {
    final settings = AppSettings();
    await tester.pumpWidget(_wrap(settings, SettingsScreen(onBack: () {})));
    await tester.pumpAndSettle();

    expect(find.text('Text size'), findsOneWidget);
    for (final label in AppSettings.textScaleLabels) {
      expect(find.text(label), findsWidgets);
    }
    expect(settings.textScaleIndex, AppSettings.defaultTextScaleIndex);

    await tester.tap(find.text('XL'));
    await tester.pumpAndSettle();

    expect(settings.textScaleIndex, 3);
    expect(settings.textScale, 1.30);
    // Written through to storage, not just held in memory.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('settings.text_scale_index'), 3);
  });

  testWidgets('settings page survives the largest step', (tester) async {
    final settings = AppSettings()..setTextScaleIndex(3);
    // No exceptions = no RenderFlex overflow at 1.30x.
    await tester.pumpWidget(
      _wrap(settings, SettingsScreen(onBack: () {}), systemScale: 1.3),
    );
    await tester.pumpAndSettle();
    expect(find.text('Text size'), findsOneWidget);
  });

  testWidgets('saved step is restored on the next launch', (tester) async {
    SharedPreferences.setMockInitialValues({'settings.text_scale_index': 2});
    final settings = AppSettings();
    await settings.load();
    expect(settings.textScaleIndex, 2);
    expect(settings.textScaleLabel, 'Large');
  });

  testWidgets('scaler combines the app step with the OS setting',
      (tester) async {
    final settings = AppSettings()..setTextScaleIndex(2); // 1.15x
    late double applied;
    await tester.pumpWidget(_wrap(
      settings,
      Builder(builder: (context) {
        applied = settings.textScalerFor(context).scale(13) / 13;
        return const SizedBox.shrink();
      }),
      systemScale: 1.2,
    ));
    // 1.15 x 1.2 — the OS setting is composed with, not replaced.
    expect(applied, closeTo(1.38, 0.001));
  });

  test('an out-of-range saved index falls back to the default', () async {
    SharedPreferences.setMockInitialValues({'settings.text_scale_index': 99});
    final settings = AppSettings();
    await settings.load();
    expect(settings.textScaleIndex, AppSettings.defaultTextScaleIndex);
  });
}
