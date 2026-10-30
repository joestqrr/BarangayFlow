// The appearance switch has a transition: the incoming palette blooms out of
// the pill that was tapped, from under a sheet of the outgoing canvas. This
// covers the wiring (main.dart's builder), the origin hand-off (Segmented
// Control → AppSettings) and the cases that must stay instant.
import 'package:barangay_flow/screens/resident/settings_screen.dart';
import 'package:barangay_flow/theme/app_colors.dart';
import 'package:barangay_flow/theme/app_settings.dart';
import 'package:barangay_flow/widgets/theme_reveal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _reveal = ValueKey('theme-reveal');

/// Same wiring as main.dart, with bare-bones ThemeData: the reveal only reads
/// the palette (resolved by brightness) and the themeMode, so fonts and
/// Material component theming play no part in what is being tested.
ThemeData _theme(AppColors c) => ThemeData(
  brightness: c.brightness,
  scaffoldBackgroundColor: c.canvas,
  canvasColor: c.canvas,
);

Widget _app(AppSettings settings) => AppSettingsScope(
  settings: settings,
  child: AnimatedBuilder(
    animation: settings,
    builder: (context, _) => MaterialApp(
      theme: _theme(AppColors.light),
      darkTheme: _theme(AppColors.dark),
      themeMode: settings.themeMode,
      themeAnimationDuration: const Duration(milliseconds: 1),
      builder: (context, child) => ThemeReveal(
        settings: settings,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: SettingsScreen(onBack: () {})),
    ),
  ),
);

/// Tap "Dark" and run far enough for the snapped theme to land and the wipe
/// to start (1ms AnimatedTheme + one animation frame).
Future<void> _tapDark(WidgetTester tester) async {
  await tester.tap(find.text('Dark'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('tapping an appearance blooms the new palette in', (
    tester,
  ) async {
    final settings = AppSettings();
    await tester.pumpWidget(_app(settings));
    await tester.pumpAndSettle();

    await _tapDark(tester);

    expect(settings.themeMode, ThemeMode.dark);
    expect(find.byKey(_reveal), findsOneWidget);

    // Finite: once the wavefront has passed the far corner, the painter is
    // gone, not just transparent.
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byKey(_reveal), findsNothing);
  });

  testWidgets('the wipe leaves the app itself interactive', (tester) async {
    final settings = AppSettings();
    await tester.pumpWidget(_app(settings));
    await tester.pumpAndSettle();

    await _tapDark(tester);
    expect(find.byKey(_reveal), findsOneWidget);

    // Mid-wipe the sheet is decorative: the pill under it still takes taps.
    await tester.tap(find.text('Light'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(settings.themeMode, ThemeMode.light);

    await tester.pump(const Duration(milliseconds: 800));
    expect(find.byKey(_reveal), findsNothing);
  });

  testWidgets('a text-size step does not wipe the screen', (tester) async {
    final settings = AppSettings();
    await tester.pumpWidget(_app(settings));
    await tester.pumpAndSettle();

    await tester.tap(find.text('XL'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    expect(settings.textScaleIndex, 3);
    expect(find.byKey(_reveal), findsNothing);
  });

  testWidgets('reduce-motion switches land instantly', (tester) async {
    tester.binding.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.binding.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );

    final settings = AppSettings();
    await tester.pumpWidget(_app(settings));
    await tester.pumpAndSettle();

    await _tapDark(tester);

    expect(settings.themeMode, ThemeMode.dark);
    expect(find.byKey(_reveal), findsNothing);
  });

  testWidgets('a switch with no tap point (OS light/dark flip) stays instant', (
    tester,
  ) async {
    final settings = AppSettings();
    await tester.pumpWidget(_app(settings));
    await tester.pumpAndSettle();

    settings.setThemeMode(ThemeMode.dark);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byKey(_reveal), findsNothing);
  });

  test('the tap origin is handed to the reveal once', () {
    final settings = AppSettings();
    settings.setThemeMode(ThemeMode.dark, origin: const Offset(40, 80));
    expect(settings.takeThemeSwitchOrigin(), const Offset(40, 80));
    expect(settings.takeThemeSwitchOrigin(), isNull);
  });
}
