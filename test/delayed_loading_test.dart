// The 3-state loading strategy: a fast fetch must never flash a skeleton.
// DelayedLoading keeps the placeholder transparent (but space-reserved) for a
// short delay, then fades it in — so a sub-300ms load just shows content.
import 'package:barangay_flow/widgets/common.dart';
import 'package:barangay_flow/widgets/figma_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double _targetOpacity(WidgetTester tester) =>
    tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;

void main() {
  testWidgets('placeholder stays hidden until the delay elapses',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: DelayedLoading(
        delay: Duration(milliseconds: 300),
        child: Text('skeleton'),
      ),
    ));

    // Reserved in the tree (so no layout jump) but fully transparent.
    expect(find.text('skeleton'), findsOneWidget);
    expect(_targetOpacity(tester), 0);

    // Still hidden just before the delay.
    await tester.pump(const Duration(milliseconds: 250));
    expect(_targetOpacity(tester), 0);

    // Delay elapses → fades in.
    await tester.pump(const Duration(milliseconds: 60));
    expect(_targetOpacity(tester), 1);

    await tester.pumpAndSettle();
    expect(_targetOpacity(tester), 1);
  });

  testWidgets('a fast load never reveals the skeleton', (tester) async {
    // Swap the placeholder for real content before the delay — the skeleton
    // must have been transparent the whole time it existed.
    await tester.pumpWidget(const MaterialApp(
      home: DelayedLoading(
        delay: Duration(milliseconds: 300),
        child: Text('skeleton'),
      ),
    ));
    expect(_targetOpacity(tester), 0);

    await tester.pumpWidget(
        const MaterialApp(home: SizedBox(child: Text('content'))));
    // Placeholder gone, content present, no flash occurred.
    expect(find.text('skeleton'), findsNothing);
    expect(find.text('content'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ShimmerCard delays before it shimmers', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: ShimmerCard(height: 90)),
    ));
    expect(_targetOpacity(tester), 0);

    await tester.pump(const Duration(milliseconds: 320));
    expect(_targetOpacity(tester), 1);

    await tester.pump(const Duration(milliseconds: 300));
  });
}
