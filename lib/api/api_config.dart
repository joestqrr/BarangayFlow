// API base URL, resolved in three layers:
//   1. Compile-time override:  --dart-define=API_BASE_URL=https://api.example
//   2. Build default, chosen by build mode — release uses [_stagingUrl],
//      debug/profile uses [_localUrl]. A release build therefore never ships
//      localhost, while a flag-less debug build still finds the dev backend.
//   3. Device override, saved from the sign-in screen's server control —
//      lets one installed APK follow the backend to a new address without a
//      rebuild (wins over both defaults).
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

const String _prefsKey = 'bf_api_base_url';

String _override = '';

/// The address requests actually use: the saved override when present,
/// otherwise the compile-time [apiBaseUrl].
///
/// One runtime exception: a web build served from `localhost` or `127.0.0.1`
/// without an explicit `API_BASE_URL` always talks to the local API. That
/// makes `flutter run -d chrome` and a plain `flutter build web` behave the
/// same on a developer machine, while a real deployment (any other host) still
/// uses the staging URL or the compile-time override.
String get resolvedApiBaseUrl {
  if (_override.isNotEmpty) return _override;
  if (_fromDefine.isEmpty && kIsWeb) {
    final host = Uri.base.host;
    if (host == 'localhost' || host == '127.0.0.1') return _localUrl;
  }
  return apiBaseUrl;
}

/// True once a custom server has been saved on this device.
bool get hasServerOverride => _override.isNotEmpty;

/// Reads the saved override once at startup. Never throws — if storage is
/// unavailable the build default is used.
Future<void> loadServerOverride() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    _override = normalizeBaseUrl(prefs.getString(_prefsKey) ?? '');
  } catch (_) {
    _override = '';
  }
}

/// Saves a custom server. An empty (or unusable) value clears the override
/// and restores the build default.
Future<void> saveServerOverride(String raw) async {
  _override = normalizeBaseUrl(raw);
  try {
    final prefs = await SharedPreferences.getInstance();
    if (_override.isEmpty) {
      await prefs.remove(_prefsKey);
    } else {
      await prefs.setString(_prefsKey, _override);
    }
  } catch (_) {
    // Storage unavailable: the override still applies for this session.
  }
}

Future<void> clearServerOverride() => saveServerOverride('');

/// Trims, supplies `http://` when the scheme is missing (so `10.0.2.2:5000`
/// shorthand works), and drops trailing slashes. Returns '' when the input
/// cannot be read as a host.
String normalizeBaseUrl(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return '';
  if (!value.contains('://')) value = 'http://$value';
  while (value.endsWith('/')) {
    value = value.substring(0, value.length - 1);
  }
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty) return '';
  return value;
}

/// Human label for the sign-in screen, e.g. `192.168.1.33:5000`.
String get serverAuthority =>
    Uri.tryParse(resolvedApiBaseUrl)?.authority ?? resolvedApiBaseUrl;
