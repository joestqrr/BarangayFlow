// The cold-start splash must never trap the app: it needs the session AND
// the artwork, but a broken asset or a slow boot must still hand off.
//
// The artwork plays to its last frame — 240 frames (4.0s @60fps: the authored
// 216-frame cut plus a 24-frame staggered outro, tools/final_outro.py) — on
// the app shell background, full-bleed, no added text or layers. By the last
// frame the outro has dissolved every layer, so the handoff crossfade in
// lib/main.dart fades the app in over a bare canvas, never over artwork.
import 'dart:convert';

import 'package:barangay_flow/screens/splash_screen.dart';
import 'package:barangay_flow/theme/app_tokens.dart';
import 'package:barangay_flow/widgets/splash_lottie.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';

Widget _app({required bool ready, required VoidCallback onDone}) {
  return MaterialApp(home: SplashScreen(ready: ready, onDone: onDone));
}

/// Mounts the splash and pumps until the artwork has decoded and mounted, then
/// one more frame so the playhead is armed.
Future<void> _mountArtwork(
  WidgetTester tester, {
  required bool ready,
  VoidCallback? onDone,
}) async {
  await tester.pumpWidget(_app(ready: ready, onDone: onDone ?? () {}));
  for (var i = 0; i < 40 && !tester.any(find.byType(Lottie)); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
  }
  expect(find.byType(Lottie), findsOneWidget);
  // The post-frame callback that arms the playhead runs at the end of a frame.
  await tester.pump();
}

void main() {
  test('bundled Lottie JSON decodes and keeps its full duration', () async {
    final composition = await loadSplashLottie();
    expect(composition, isNotNull);
    // 240 frames at 60fps = 4.0s (216 authored + 24 hold).
    // Guards against a future accidental trim.
    expect(composition!.duration, const Duration(milliseconds: 4000));
  });

  test('splash surface matches the artwork\'s own background layer', () async {
    // The native launch window, the Flutter splash Scaffold and the artwork's
    // own "bg" layer must be the same colour, or the boot shows a tone step
    // between them (native #FBFAF8 -> canvas #F6F5F1 -> artwork #FBFAF8, or a
    // dark band around a white artwork in dark mode). Reading the fill out of
    // the JSON keeps AppTokens.splashBg honest if the artwork is re-exported.
    final raw = await rootBundle.loadString(splashLottieAsset);
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final layers = (json['layers'] as List).cast<Map<String, dynamic>>();
    final bg = layers.firstWhere((l) => l['nm'] == 'bg');
    final shapes = (bg['shapes'] as List).cast<Map<String, dynamic>>();
    final fill = shapes
        .expand((g) => (g['it'] as List).cast<Map<String, dynamic>>())
        .firstWhere((it) => it['ty'] == 'fl');
    final k = ((fill['c'] as Map)['k'] as List).cast<num>();

    final color = Color.fromARGB(
      (k[3] * 255).round(),
      (k[0] * 255).round(),
      (k[1] * 255).round(),
      (k[2] * 255).round(),
    );
    expect(color, AppTokens.splashBg);
  });

  test('missing asset resolves to null so the fallback can render', () async {
    expect(
      await loadSplashLottie(asset: 'assets/lottie/does-not-exist.json'),
      isNull,
    );
  });

  testWidgets('the artwork appears parked on frame 0, never mid-play',
      (tester) async {
    await _mountArtwork(tester, ready: false);

    // Whatever the decode cost, the artwork must enter at frame 0: appearing
    // part-way through is what made the intro look like it had already played.
    final lottie = tester.widget<Lottie>(find.byType(Lottie));
    expect(lottie.controller!.value, 0.0);
    expect(lottie.fit, BoxFit.contain);
  });

  testWidgets('splash surface is the artwork background in light and dark',
      (tester) async {
    for (final mode in [ThemeMode.light, ThemeMode.dark]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTokens.theme(),
          darkTheme: AppTokens.darkTheme(),
          themeMode: mode,
          home: SplashScreen(ready: true, onDone: () {}),
        ),
      );
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(
        scaffold.backgroundColor,
        AppTokens.splashBg,
        reason: 'the splash must not follow AppColors.canvas ($mode)',
      );
    }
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

    // The handoff must not fire on a splash that is still showing nothing.
    await _mountArtwork(tester, ready: true, onDone: () => done = true);

    // The playhead waits for the first frame to be *presented* before it
    // moves — the OS launch screen is still covering the app until then — and
    // then holds [leadIn] while that cover fades out. Under `flutter test`
    // nothing is ever rasterized, so the bounded wait is what applies.
    final duration = composition!.duration;
    await tester.pump(SplashScreen.onScreenWait);
    await tester.pump(SplashScreen.leadIn);
    await tester.pump(duration - const Duration(milliseconds: 100));
    expect(done, isFalse, reason: 'the artwork is still mid-play');

    await tester.pump(const Duration(milliseconds: 200));
    expect(done, isTrue, reason: 'handoff starts only after the full artwork');
  });

  testWidgets('holds the playhead until the artwork is actually on screen',
      (tester) async {
    await _mountArtwork(tester, ready: true);

    // Still parked on frame 0: the first frames of the artwork are the bloom
    // fade and the mark pop, and they must not run behind the OS launch
    // screen — that is what made the artwork appear already half-played.
    await tester.pump(const Duration(milliseconds: 100));
    final lottie = tester.widget<Lottie>(find.byType(Lottie));
    expect(lottie.controller!.value, 0.0);

    // ...and moving once the frame has been presented.
    await tester.pump(SplashScreen.onScreenWait);
    await tester.pump(SplashScreen.leadIn);
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      tester.widget<Lottie>(find.byType(Lottie)).controller!.value,
      greaterThan(0.0),
    );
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
