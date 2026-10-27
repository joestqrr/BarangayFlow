// Loads the splash artwork as plain Lottie JSON.
//
// The final splash ships `assets/lottie/barangayflow_splashFINAL WHITE.json`
// so the animation can be read and edited directly (the .lottie archive is
// just a zip around this file). The wrapper exists only to turn a
// missing/corrupt asset into `null`, so the splash can fall back instead of
// crashing the boot path.
import 'package:flutter/services.dart';
import 'package:lottie/lottie.dart';

const String splashLottieAsset =
    'assets/lottie/barangayflow_splashFINAL WHITE.json';

Future<LottieComposition?> loadSplashLottie({
  AssetBundle? bundle,
  String asset = splashLottieAsset,
}) async {
  try {
    return await AssetLottie(asset, bundle: bundle).load();
  } catch (_) {
    return null;
  }
}
