// PageThrough must never show two pages at once, and must never tear a
// page down mid-transition. The old AnimatedSwitcher kept outgoing +
// incoming stacked in the same slot and crossfaded them, so opaque panels
// blended mid-transition and text sat stacked on text.
import 'package:barangay_flow/widgets/page_through.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _tagged(String label) => SizedBox(
      key: ValueKey(label),
      height: 200,
      child: Text('page-$label'),
    );

/// Page labels currently mounted in the tree.
List<String> _pages(WidgetTester tester) {
  final mounted = <String>[];
  for (final label in ['a', 'b', 'c']) {
    if (find.text('page-$label').evaluate().isNotEmpty) mounted.add(label);
  }
  return mounted;
}

/// Opacity currently driving the visible page. Always wrapped, so a page
/// is never unmounted just to fade it.
double _opacity(WidgetTester tester) =>
    tester.widget<Opacity>(find.byType(Opacity)).opacity;

/// Translation offset of the visible page (the only Transform in this rig).
Offset _offset(WidgetTester tester) {
  final v = tester
      .widget<Transform>(find.byType(Transform))
      .transform
      .getTranslation();
  return Offset(v.x, v.y);
}

/// Pages that record how many times they were actually initialized. A page
/// torn down mid-transition (state lost, futures re-run, scroll reset)
/// re-initializes, which is what made navigation feel like a flicker.
final Map<String, int> _initCounts = {};

class _CountedPage extends StatefulWidget {
  const _CountedPage(this.label, {super.key});

  final String label;

  @override
  State<_CountedPage> createState() => _CountedPageState();
}

/// Keyed so a different page is a different element (unlike two pages of
/// the same type, which reuse State and hide a teardown).
Widget _counted(String label) =>
    _CountedPage(label, key: ValueKey('counted-$label'));

class _CountedPageState extends State<_CountedPage> {
  @override
  void initState() {
    super.initState();
    _initCounts[widget.label] = (_initCounts[widget.label] ?? 0) + 1;
  }

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 200, child: Text('page-${widget.label}'));
}

void main() {
  setUp(_initCounts.clear);

  testWidgets('settled state renders only the current child', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'a', child: _tagged('a'))),
    );

    expect(_pages(tester), ['a']);
    expect(_opacity(tester), 1.0);
  });

  testWidgets('changing the tag never renders two children at once',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'a', child: _tagged('a'))),
    );
    expect(_pages(tester), ['a']);
    expect(_opacity(tester), 1.0);

    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'b', child: _tagged('b'))),
    );
    // Exit started: the old page alone at full opacity.
    expect(_pages(tester), ['a']);

    // Every sampled frame must hold exactly one page.
    for (int i = 0; i < 14; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      expect(_pages(tester).length, 1,
          reason: 'two pages mounted at sample $i');
    }

    await tester.pump(const Duration(milliseconds: 400));
    expect(_pages(tester), ['b']);
    expect(_opacity(tester), 1.0);
  });

  testWidgets('the new page only appears after the old one is gone',
      (tester) async {
    const outMs = Duration(milliseconds: 150);
    const inMs = Duration(milliseconds: 260);
    await tester.pumpWidget(
      MaterialApp(
        home: PageThrough(
          tag: 'a',
          outDuration: outMs,
          inDuration: inMs,
          child: _tagged('a'),
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PageThrough(
          tag: 'b',
          outDuration: outMs,
          inDuration: inMs,
          child: _tagged('b'),
        ),
      ),
    );

    double? lastOpacityOfOldPage;
    for (int i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      final pages = _pages(tester);
      // The invariant that fixes the overlap bug.
      expect(pages.length, 1, reason: 'two pages mounted at sample $i');
      final current = pages.single;
      if (current == 'a') {
        lastOpacityOfOldPage = _opacity(tester);
      } else {
        // The new page must not mount until the old one had faded out.
        expect(lastOpacityOfOldPage, isNotNull);
        expect(lastOpacityOfOldPage!, lessThan(0.35),
            reason: 'new page appeared while the old one was still visible');
        // And it must start hidden, not pop in.
        expect(_opacity(tester), lessThan(0.5));
        return;
      }
    }
    fail('never swapped to the new page');
  });

  testWidgets('same tag updates in place without animating or remounting',
      (tester) async {
    var builds = 0;
    Widget counter(String label) {
      return Builder(
        builder: (_) {
          builds++;
          return Text('page-$label');
        },
      );
    }

    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'a', child: counter('a'))),
    );
    expect(find.text('page-a'), findsOneWidget);
    expect(builds, 1);

    // Simulates a data refresh: same page, new child instance.
    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'a', child: counter('a2'))),
    );
    expect(find.text('page-a2'), findsOneWidget);
    // Rendered immediately — no fade, no remount.
    expect(builds, 2);
    expect(_opacity(tester), 1.0);
  });

  testWidgets('a page is never torn down mid-transition', (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'a', child: _counted('a'))),
    );
    expect(_initCounts['a'], 1);

    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'b', child: _counted('b'))),
    );

    // Sample across the whole transition: the leaving page must stay
    // mounted the entire time, and the arriving one must mount exactly once.
    for (int i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      expect(_initCounts['a'], 1,
          reason: 'leaving page was torn down at sample $i');
      expect(_initCounts['b'] ?? 0, lessThanOrEqualTo(1),
          reason: 'arriving page initialized twice at sample $i');
    }

    await tester.pump(const Duration(milliseconds: 500));
    expect(_pages(tester), ['b']);
    expect(_initCounts['b'], 1);
    // The old page is gone exactly once — no double mount.
    expect(_initCounts['a'], 1);
  });

  testWidgets('rapid switching skips queued exits', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PageThrough(
          tag: 'a',
          outDuration: const Duration(milliseconds: 150),
          inDuration: const Duration(milliseconds: 150),
          child: _tagged('a'),
        ),
      ),
    );

    // Two view changes back to back while the first exit is still running.
    await tester.pumpWidget(
      MaterialApp(
        home: PageThrough(
          tag: 'b',
          outDuration: const Duration(milliseconds: 150),
          inDuration: const Duration(milliseconds: 150),
          child: _tagged('b'),
        ),
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PageThrough(
          tag: 'c',
          outDuration: const Duration(milliseconds: 150),
          inDuration: const Duration(milliseconds: 150),
          child: _tagged('c'),
        ),
      ),
    );
    // Still the original page; the queued exit was skipped, not double-run.
    expect(_pages(tester), ['a']);

    await tester.pump(const Duration(milliseconds: 220));
    expect(_pages(tester), ['c']);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_pages(tester), ['c']);
    expect(_opacity(tester), 1.0);
  });

  testWidgets('main -> sub-page slides: old exits left, new enters right',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'a', child: _tagged('a'))),
    );

    // Open a sub-page: level 0 -> 1.
    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'b', level: 1, child: _tagged('b'))),
    );

    // First frame after the exit starts only spins the ticker up.
    await tester.pump(const Duration(milliseconds: 20));
    // Mid-exit: the old page is drifting left.
    await tester.pump(const Duration(milliseconds: 40));
    expect(_offset(tester).dx, lessThan(0));

    // Past the swap: the new page is settling in from the right.
    await tester.pump(const Duration(milliseconds: 220));
    expect(_offset(tester).dx, greaterThan(0));

    await tester.pump(const Duration(milliseconds: 500));
    expect(_offset(tester).dx, closeTo(0, 0.01));
    expect(_opacity(tester), 1.0);
  });

  testWidgets('sub-page -> main slides back: old exits right, new enters left',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'a', level: 1, child: _tagged('a'))),
    );

    // Go back up to a main page: level 1 -> 0.
    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'b', child: _tagged('b'))),
    );

    // First frame after the exit starts only spins the ticker up.
    await tester.pump(const Duration(milliseconds: 20));
    // Mid-exit: the sub-page drifts right.
    await tester.pump(const Duration(milliseconds: 40));
    expect(_offset(tester).dx, greaterThan(0));

    // Past the swap: the main page settles in from the left.
    await tester.pump(const Duration(milliseconds: 220));
    expect(_offset(tester).dx, lessThan(0));

    await tester.pump(const Duration(milliseconds: 500));
    expect(_offset(tester).dx, closeTo(0, 0.01));
    expect(_opacity(tester), 1.0);
  });

  testWidgets('two main pages still fade straight down (no slide)',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'a', child: _tagged('a'))),
    );

    await tester.pumpWidget(
      MaterialApp(home: PageThrough(tag: 'b', child: _tagged('b'))),
    );

    // Mid-exit: pure vertical fade-through drift, zero horizontal travel.
    // First pump spins the ticker up, second one is mid-exit.
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 40));
    expect(_offset(tester).dx, 0.0);
    expect(_offset(tester).dy, greaterThan(0));

    await tester.pump(const Duration(milliseconds: 500));
    // The entrance ticker starts mid-way through the long pump above; one
    // more frame lets it complete (test tickers only tick once per pump).
    await tester.pump(const Duration(milliseconds: 300));
    expect(_offset(tester).dx, closeTo(0, 0.01));
    expect(_offset(tester).dy, closeTo(0, 0.01));
  });
}
