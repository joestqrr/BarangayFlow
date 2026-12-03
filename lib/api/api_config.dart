// API base URL, resolved in two layers:
//   1. Compile-time override:  --dart-define=API_BASE_URL=https://api.example
//   2. Build default, chosen by build mode — release uses [_stagingUrl],
//      debug/profile uses [_localUrl]. A release build therefore never ships
//      localhost, while a flag-less debug build still finds the dev backend.
//
// There is deliberately no in-app address editor: the address now comes from
// the build (`run-phone.bat` passes this PC's LAN IP), so a demo build and a
// release build each know where to look without a control on the sign-in form.
import 'package:flutter/foundation.dart' show kIsWeb, kReleaseMode;

/// Value of `--dart-define=API_BASE_URL=...`; empty when the flag is absent.
const String _fromDefine = String.fromEnvironment('API_BASE_URL');

/// Public staging endpoint (Cloudflare quick tunnel) used by release builds
/// that don't pass `API_BASE_URL`. TEMPORARY: a quick-tunnel hostname rotates
/// every time cloudflared restarts, so replace this with a stable named
/// tunnel or the real API domain before an actual release.
const String _stagingUrl =
    'https://amounts-necessarily-burner-controversial.trycloudflare.com';

/// Local backend for debug/profile builds on this dev machine.
const String _localUrl = 'http://localhost:5000';

/// Build default, resolved at compile time.
const String apiBaseUrl = _fromDefine != ''
    ? _fromDefine
    : (kReleaseMode ? _stagingUrl : _localUrl);

/// The address requests actually use.
///
/// One runtime exception: a web build served from `localhost` or `127.0.0.1`
/// without an explicit `API_BASE_URL` always talks to the local API. That
/// makes `flutter run -d chrome` and a plain `flutter build web` behave the
/// same on a developer machine, while a real deployment (any other host) still
/// uses the staging URL or the compile-time override.
String get resolvedApiBaseUrl {
  if (_fromDefine.isEmpty && kIsWeb) {
    final host = Uri.base.host;
    if (host == 'localhost' || host == '127.0.0.1') return _localUrl;
  }
  return apiBaseUrl;
}
