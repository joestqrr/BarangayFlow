// Prototype smoke test: app boots to resident home.
import 'package:barangay_flow/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('BarangayFlow boots to resident home', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const BarangayFlowApp());
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Hi, Maria'), findsOneWidget);
    expect(find.text('BarangayFlow'), findsWidgets);
  });
}
