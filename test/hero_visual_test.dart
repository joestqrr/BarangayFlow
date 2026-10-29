// The hero's front document is the focal element on the brand gradient, so it
// follows the theme: white sheet in light mode, deep indigo sheet in dark mode
// (a fixed white sheet glared on the dark hero and hid the back document).
import 'package:barangay_flow/theme/app_colors.dart';
import 'package:barangay_flow/widgets/figma_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pumpHero(WidgetTester tester, Brightness brightness) async {
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(brightness: brightness),
    home: const Scaffold(body: Center(child: HeroVisual())),
  ));
  // HeroVisual starts a repeating orbit plus flutter_animate's delayed play;
  // let those timers fire so the test doesn't end with one pending.
  await tester.pump(const Duration(milliseconds: 100));
}

BoxDecoration _frontDocDecoration(WidgetTester tester) {
  final container = tester.widget<Container>(
    find.byKey(const ValueKey('hero-doc-front')),
  );
  return container.decoration! as BoxDecoration;
}

Color? _frontDocGlyphColor(WidgetTester tester) {
  final icon = tester.widget<Icon>(
    find.descendant(
      of: find.byKey(const ValueKey('hero-doc-front')),
      matching: find.byIcon(Icons.verified),
    ),
  );
  return icon.color;
}

void main() {
  testWidgets('light mode keeps the white sheet with the brand glyph',
      (tester) async {
    await _pumpHero(tester, Brightness.light);

    expect(_frontDocDecoration(tester).color, AppColors.light.docFrontBg);
    expect(_frontDocGlyphColor(tester), AppColors.light.docFrontFg);
  });

  testWidgets('dark mode darkens the front sheet like the one behind it',
      (tester) async {
    await _pumpHero(tester, Brightness.dark);

    final bg = _frontDocDecoration(tester).color!;
    expect(bg, AppColors.dark.docFrontBg);
    expect(_frontDocGlyphColor(tester), AppColors.dark.docFrontFg);

    // Dark enough to sit on the hero without glaring — and still a step
    // lighter than the back sheet so the two documents stay distinct.
    expect(bg.computeLuminance(), lessThan(0.10));
    expect(bg.computeLuminance(),
        greaterThan(AppColors.dark.docBackBg.computeLuminance()));
  });

  testWidgets('the sheet actually changes with the theme', (tester) async {
    expect(AppColors.light.docFrontBg, isNot(AppColors.dark.docFrontBg));
    expect(AppColors.light.docFrontFg, isNot(AppColors.dark.docFrontFg));
  });
}
