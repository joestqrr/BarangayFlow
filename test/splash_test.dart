// The cold-start splash must never trap the app: it needs the session AND
// the artwork, but a broken asset or a slow boot must still hand off.
//
// The artwork plays to its last frame — 240 frames (4.0s @60fps: the authored
// 216-frame cut plus a 24-frame staggered outro, tools/final_outro.py) — on
// the app shell background, full-bleed, no added text or layers. By the last
// frame the outro has dissolved every layer, so the handoff crossfade in
// lib/main.dart fades the app in over a bare canvas, never over artwork.
import 'package:barangay_flow/screens/splash_screen.dart';
import 'package:barangay_flow/widgets/splash_lottie.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

Widget _app({required bool ready, required VoidCallback onDone}) {
  return MaterialApp(home: SplashScreen(ready: ready, onDone: onDone));
}

void main() {
  test('bundled Lottie JSON decodes and keeps its full duration', () async {
    final composition = await loadSplashLottie();
    expect(composition, isNotNull);
    // 240 frames at 60fps = 4.0s (216 authored + 24 hold).
    // Guards against a future accidental trim.
    expect(composition!.duration, const Duration(milliseconds: 4000));
  });

  test('missing asset resolves to null so the fallback can render', () async {
    expect(
      await loadSplashLottie(asset: 'assets/lottie/does-not-exist.json'),
      isNull,
    );
  });

  testWidgets('splash renders the artwork only — no text chrome',
      (tester) async {
    await tester.pumpWidget(_app(ready: true, onDone: () {}));
    await tester.pump();

    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('plays the artwork to its last frame before handing off',
      (tester) async {
    var done = false;
    final composition = await tester.runAsync(loadSplashLottie);
    expect(composition, isNotNull);

    await tester.pumpWidget(_app(ready: true, onDone: () => done = true));
    // Let the decoded composition mount; the handoff must not fire on a splash
    // that is still showing nothing.
    for (var i = 0; i < 40 && !tester.any(find.byType(Lottie)); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
    expect(find.byType(Lottie), findsOneWidget);

    // The outro dissolves every layer by the final frame, so the artwork
    // must play right up to the end before the app may appear.
    final duration = composition!.duration;
    await tester.pump(duration - const Duration(milliseconds: 100));
    expect(done, isFalse, reason: 'the artwork is still mid-play');

    await tester.pump(const Duration(milliseconds: 200));
    expect(done, isTrue, reason: 'handoff starts only after the full artwork');
  });

  testWidgets('never hands off before the minimum duration', (tester) async {
    var done = false;
    await tester.pumpWidget(_app(ready: true, onDone: () => done = true));

    await tester.pump(const Duration(milliseconds: 300));
    expect(done, isFalse);
  });

  testWidgets('waits for the session when the artwork is already done',
      (tester) async {
    var done = false;
    await tester.pumpWidget(_app(ready: false, onDone: () => done = true));

    await tester.pump(SplashScreen.maxDuration + const Duration(seconds: 1));
    expect(done, isFalse);

    // Session finishes late: didUpdateWidget must hand off without a new timer.
    await tester.pumpWidget(_app(ready: true, onDone: () => done = true));
    await tester.pump();
    expect(done, isTrue);
  });

  testWidgets('hands off by the safety cap if the artwork never reports done',
      (tester) async {
    var done = false;
    await tester.pumpWidget(_app(ready: true, onDone: () => done = true));

    await tester.pump(SplashScreen.maxDuration);
    await tester.pump();
    expect(done, isTrue);
  });
}
