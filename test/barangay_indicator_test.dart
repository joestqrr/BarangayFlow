// "Which barangay am I acting in?" — the indicator on resident, staff and
// admin surfaces. A wrong-tenant action is the expensive mistake, so the badge
// has to be present and has to fit.
import 'package:barangay_flow/screens/staff/staff_chrome.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:barangay_flow/widgets/common.dart';
import 'package:barangay_flow/widgets/phone_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
      theme: AppTokens.theme(),
      home: Scaffold(body: child),
    );

void _noop() {}

void main() {
  testWidgets('the badge names the account barangay', (tester) async {
    await tester.pumpWidget(_app(const BarangayBadge(name: 'Poblacion 9')));
    expect(find.text('Poblacion 9'), findsOneWidget);
    expect(find.byIcon(Icons.location_on_outlined), findsOneWidget);
  });

  testWidgets('a platform account says All barangays', (tester) async {
    await tester.pumpWidget(_app(const BarangayBadge()));
    expect(find.text('All barangays'), findsOneWidget);
    expect(find.byIcon(Icons.public), findsOneWidget);
  });

  testWidgets('the resident home header carries the pill', (tester) async {
    await tester.pumpWidget(
      _app(const MobileHeader(barangay: 'La Union')),
    );
    expect(find.byType(BarangayBadge), findsOneWidget);
    expect(find.text('La Union'), findsOneWidget);
  });

  testWidgets('a titled resident header shows it under the title',
      (tester) async {
    await tester.pumpWidget(
      _app(const MobileHeader(title: 'My Requests', barangay: 'La Union')),
    );
    expect(find.text('My Requests'), findsOneWidget);
    expect(find.text('La Union'), findsOneWidget);
    // No room for a pill beside the centred title; the line carries the fact.
    expect(find.byType(BarangayBadge), findsNothing);
  });

  testWidgets('the home header fits a narrow phone with a long name',
      (tester) async {
    tester.view.physicalSize = const Size(360, 120);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _app(const MobileHeader(
        barangay: 'Barangay Poblacion Nueve',
        onNotifications: _noop,
      )),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('the staff header carries the badge', (tester) async {
    await tester.pumpWidget(
      _app(const StaffHeader(
        title: 'Overview',
        subtitle: 'Today at your barangay.',
        barangay: 'Poblacion 9',
      )),
    );
    expect(find.byType(BarangayBadge), findsOneWidget);
    expect(find.text('Poblacion 9'), findsOneWidget);
  });

  testWidgets('the staff header still fits a narrow window', (tester) async {
    tester.view.physicalSize = const Size(520, 200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final search = TextEditingController();
    addTearDown(search.dispose);
    await tester.pumpWidget(
      _app(StaffHeader(
        title: 'Requests',
        subtitle: 'Every request filed at this barangay.',
        barangay: 'Poblacion 9',
        searchCtl: search,
      )),
    );
    // A RenderFlex overflow would surface here as a failed expectation.
    expect(tester.takeException(), isNull);
  });

  testWidgets('no badge renders when the caller passes nothing', (tester) async {
    await tester.pumpWidget(
      _app(const StaffHeader(title: 'Overview', subtitle: 'Today.')),
    );
    expect(find.byType(BarangayBadge), findsNothing);
  });
}
