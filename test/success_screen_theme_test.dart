// The success screen sits on a radial halo that has to fade into the page
// background. It used to fade into `onBrand` (white in both themes), which in
// dark mode washed the whole screen white and buried the muted copy in it.
import 'package:barangay_flow/screens/resident/resident_flow.dart';
import 'package:barangay_flow/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pumpSuccess(WidgetTester tester, Brightness brightness) async {
  await tester.pumpWidget(MaterialApp(
    theme: ThemeData(brightness: brightness),
    home: Scaffold(
      body: SuccessScreen(
        refNo: 'BF-2026-000077',
        onNavigate: (v, {docId, requestId, refNo, draftId}) {},
      ),
    ),
  ));
  // Let SoftRise / SuccessCheck settle so no animation timer is left pending.
  await tester.pump(const Duration(milliseconds: 800));
  await tester.pump(const Duration(milliseconds: 800));
}

RadialGradient _halo(WidgetTester tester) {
  final container = tester.widget<Container>(
    find.byKey(const ValueKey('success-halo')),
  );
  return (container.decoration! as BoxDecoration).gradient! as RadialGradient;
}

/// WCAG relative-luminance contrast ratio.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  for (final brightness in Brightness.values) {
    final c = brightness == Brightness.dark ? AppColors.dark : AppColors.light;

    testWidgets('${brightness.name}: halo fades into the page background',
        (tester) async {
      await _pumpSuccess(tester, brightness);

      final gradient = _halo(tester);
      expect(gradient.colors.first, c.successHalo);
      expect(gradient.colors.last, c.canvas);
      // onBrand is white in both modes — the bug this guards against.
      expect(gradient.colors.last, isNot(c.onBrand));
    });

    testWidgets('${brightness.name}: copy clears AA over the halo',
        (tester) async {
      // The paragraph is painted on top of the halo's centre, the brightest
      // point of the gradient — that is the worst case for contrast.
      expect(_contrast(c.muted, c.successHalo), greaterThanOrEqualTo(4.5));
      expect(_contrast(c.muted, c.canvas), greaterThanOrEqualTo(4.5));
    });
  }
}
