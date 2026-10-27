// The New Request step line must fill gradually, not snap to the accent
// colour the instant the resident advances a step.
import 'package:barangay_flow/widgets/figma_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('step line fills the new segment gradually', (tester) async {
    Widget line(int active) => MaterialApp(
          home: Scaffold(body: StepLine(active: active, count: 2)),
        );

    List<double?> factors() => tester
        .widgetList<FractionallySizedBox>(find.byType(FractionallySizedBox))
        .map((w) => w.widthFactor)
        .toList();

    await tester.pumpWidget(line(0));
    await tester.pump(const Duration(milliseconds: 600));
    expect(factors(), [1.0, 0.0]);

    // Advancing to step 2 starts the second segment at zero and grows it.
    await tester.pumpWidget(line(1));
    await tester.pump(const Duration(milliseconds: 200));
    expect(factors()[1], greaterThan(0));
    expect(factors()[1], lessThan(1));

    await tester.pump(const Duration(milliseconds: 400));
    expect(factors()[1], 1.0);
  });
}
