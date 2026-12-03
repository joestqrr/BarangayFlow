// The site-wide chrome is footer-only: the header strip was removed by
// request, so only the copyright line should remain.
//
// The footer is a SIBLING of the child, not inside it — that is how the real
// shells use it (AppChrome(child: PhoneShell(...))). So the harness must give
// the child its own Scaffold rather than wrapping the chrome in one; wrapping
// it would hand the footer a Material ancestor it does not really have.
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:barangay_flow/widgets/app_chrome.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTokens.theme(),
      home: AppChrome(
        systemName: 'BarangayFlow',
        child: const Scaffold(body: Center(child: Text('page body'))),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('chrome keeps the copyright line', (tester) async {
    await _pump(tester);
    expect(
      find.text('© 2026 BarangayFlow. All rights reserved.'),
      findsOneWidget,
    );
    expect(find.text('page body'), findsOneWidget);
  });

  testWidgets('chrome no longer draws the system name or header links',
      (tester) async {
    await _pump(tester);
    // The name now appears only inside the copyright line, never as its own
    // header text, and the upper-right link strip is gone entirely.
    expect(find.text('BarangayFlow'), findsNothing);
    expect(find.text('Home'), findsNothing);
    expect(find.text('Log-in'), findsNothing);
    expect(find.text('Register'), findsNothing);
  });

  testWidgets('footer draws no filled band of its own', (tester) async {
    await _pump(tester);
    // A decorated Container is what produced the grey block. Scope the check to
    // the footer's subtree; the page body is free to use Containers.
    final footer = find.ancestor(
      of: find.text('© 2026 BarangayFlow. All rights reserved.'),
      matching: find.byType(Material),
    );
    final decorations = tester
        .widgetList<Container>(
          find.descendant(of: footer.first, matching: find.byType(Container)),
        )
        .where((c) => c.decoration != null);
    expect(decorations, isEmpty);
  });

  testWidgets('footer paints no surface of its own', (tester) async {
    await _pump(tester);
    // Regression: the footer's Material was filled with the canvas colour. It
    // only spanned its own text width, so its edges showed against the page as
    // a sharp band behind the copyright line (clearest in dark mode). The
    // ColoredBox above the Column already paints the background, so this
    // Material exists only to supply the text style and must paint nothing.
    final material = tester.widget<Material>(
      find
          .ancestor(
            of: find.text('© 2026 BarangayFlow. All rights reserved.'),
            matching: find.byType(Material),
          )
          .first,
    );
    expect(material.type, MaterialType.transparency);
  });

  testWidgets('footer spans the full width', (tester) async {
    await _pump(tester);
    // The Column must stretch its children: a centred footer sized itself to
    // the copyright text, leaving a short band with visible left/right edges.
    final footer = tester.getRect(
      find.ancestor(
        of: find.text('© 2026 BarangayFlow. All rights reserved.'),
        matching: find.byType(Material),
      ).first,
    );
    final screen = tester.getRect(find.byType(AppChrome));
    expect(footer.left, closeTo(screen.left, 0.5));
    expect(footer.right, closeTo(screen.right, 0.5));
  });

  testWidgets('footer text carries no underline decoration', (tester) async {
    await _pump(tester);
    // Regression: without a Material ancestor the footer inherited the
    // WidgetsApp fallback style, which paints a yellow double underline under
    // every glyph.
    final footer = tester.widget<Text>(
      find.text('© 2026 BarangayFlow. All rights reserved.'),
    );
    expect(footer.style?.decoration, isNull);

    final resolved = DefaultTextStyle.of(
      tester.element(find.text('© 2026 BarangayFlow. All rights reserved.')),
    );
    expect(resolved.style.decoration, isNot(TextDecoration.underline));
    expect(
      resolved.style.decorationColor,
      isNot(const Color(0xFFFFFF00)),
    );
  });
}
