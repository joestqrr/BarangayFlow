// Status visuals: the verification filter chip and the timeline connector.
//
// Two Phase D / timeline regressions this pins down:
//   - the verification queue's chips were the one chip in the app still drawing
//     `Colors.white` on `c.primary` (2.6:1 in dark mode, because dark primary is
//     the light pastel meant for text) at a raw 12px and only 33px tall;
//   - the timeline connector was a fixed 30px, so any node carrying a wrapped
//     `staff_remarks` grew the row past dot+line and left a visible gap before
//     the next dot.
import 'package:barangay_flow/api/api_client.dart';
import 'package:barangay_flow/screens/staff/staff_verifications.dart';
import 'package:barangay_flow/theme/app_colors.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:barangay_flow/widgets/status_timeline.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Always fails to load: the chips sit outside the page's FutureBuilder, so
/// this keeps the test about the chip and nothing else.
class _FailingApi extends ApiClient {
  _FailingApi() : super(baseUrl: 'http://localhost:1', tokenReader: () => 't');

  @override
  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    throw ApiException('offline', 503);
  }
}

/// The connector is the only Container in a timeline row that carries a bare
/// `color` — the dot paints a BoxDecoration instead. (Container folds its
/// `width:` into `constraints`, so the width is checked there.)
final _connector = find.byWidgetPredicate((w) =>
    w is Container &&
    w.color != null &&
    w.decoration == null &&
    w.constraints == BoxConstraints.tightFor(width: 2));

Finder _dotIn(Finder row) => find.descendant(
      of: row,
      matching: find.byWidgetPredicate((w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).borderRadius ==
              BorderRadius.circular(10)),
    );

void main() {
  group('verification filter chip', () {
    Future<void> pumpQueue(WidgetTester tester, ThemeData theme) async {
      tester.view.physicalSize = const Size(900, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: theme,
        home: Scaffold(body: VerificationQueuePage(api: _FailingApi())),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('the lit chip uses onBrand on primaryFill in dark mode',
        (tester) async {
      await pumpQueue(tester, AppTokens.darkTheme());
      const palette = AppColors.dark;

      final label = tester.widget<Text>(find.text('To review'));
      expect(label.style?.color, palette.onBrand,
          reason: 'white on dark primary was 2.6:1');

      final chip = tester.widget<Container>(
        find.ancestor(of: find.text('To review'), matching: find.byType(Container)).first,
      );
      expect((chip.decoration as BoxDecoration).color, palette.primaryFill);
    });

    testWidgets('the chip is a 44px target at the token font size',
        (tester) async {
      await pumpQueue(tester, AppTokens.theme());

      final label = tester.widget<Text>(find.text('To review'));
      expect(label.style?.fontSize, AppTokens.fsSmall);

      final chipRect = tester.getRect(
        find.ancestor(of: find.text('To review'), matching: find.byType(Container)).first,
      );
      expect(chipRect.height, greaterThanOrEqualTo(44));
    });

    testWidgets('an unlit chip keeps muted ink', (tester) async {
      await pumpQueue(tester, AppTokens.darkTheme());
      final label = tester.widget<Text>(find.text('Verified'));
      expect(label.style?.color, AppColors.dark.muted);
    });
  });

  group('timeline connector', () {
    Future<void> pumpTwoNodes(WidgetTester tester,
        {String? remarks}) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppTokens.theme(),
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TimelineNodeRow(
                  TimelineNode('Under Review', TimelineState.current,
                      sub: 'Oct 17, 2026 · 9:02 AM', remarks: remarks),
                  false,
                ),
                TimelineNodeRow(
                  TimelineNode('Processing', TimelineState.todo, sub: 'Pending'),
                  true,
                ),
              ],
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 300));
    }

    testWidgets('a short node draws a connector that reaches the next dot',
        (tester) async {
      await pumpTwoNodes(tester);

      final connector = tester.getRect(_connector);
      final nextDot = tester.getRect(_dotIn(find.byType(TimelineNodeRow).at(1)));
      expect(connector.bottom, closeTo(nextDot.top, 0.5));
    });

    testWidgets('a wrapped remark still leaves no gap before the next dot',
        (tester) async {
      await pumpTwoNodes(tester,
          remarks: 'Please bring a valid ID and the original copy of your '
              'barangay clearance when you pick this up.');

      final row = tester.getSize(find.byType(TimelineNodeRow).at(0));
      final connector = tester.getRect(_connector);

      // The row is taller than the old fixed dot(26) + line(30) budget, which
      // is exactly the case that used to open a gap.
      expect(row.height, greaterThan(56));
      expect(connector.height, greaterThan(30));

      final nextDot = tester.getRect(_dotIn(find.byType(TimelineNodeRow).at(1)));
      expect(connector.bottom, closeTo(nextDot.top, 0.5));
    });
  });
}
