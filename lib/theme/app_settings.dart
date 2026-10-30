// App-wide display preferences: text size, and (Phase 3) theme mode.
//
// One ChangeNotifier owned by main(), persisted with SharedPreferences —
// the same store auth_session/api_config already use, so there is no new
// dependency and no new failure mode. Loaded BEFORE runApp so the first
// frame is already at the resident's chosen size (no visible re-flow).
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings extends ChangeNotifier {
  static const _kTextScale = 'settings.text_scale_index';
  static const _kThemeMode = 'settings.theme_mode';

  /// Four discrete steps, not a free slider.
  ///
  /// The UI has fixed-height furniture (72px bottom nav, 64px headers,
  /// pills, table headers), so four hand-tested stops are honest about
  /// what actually fits; an untested continuum is not. The labels are
  /// the resident-facing names, the numbers are the scale factors.
  static const List<double> textScaleSteps = [0.90, 1.00, 1.15, 1.30];
  static const List<String> textScaleLabels = ['Small', 'Default', 'Large', 'XL'];
  static const int defaultTextScaleIndex = 1;

  /// Total scaling is capped: a 2.0x OS setting multiplied by our 1.30
  /// step would be 2.6x and shatter every fixed row in the app. This is
  /// the one place we push back on the OS, and only past the point where
  /// the layout stops being usable at all.
  static const double _minTotalScale = 0.80;
  static const double _maxTotalScale = 1.80;

  int _textScaleIndex = defaultTextScaleIndex;
  ThemeMode _themeMode = ThemeMode.system;

  /// Where the last appearance tap happened, in global (window) coordinates.
  ///
  /// Transient UI hand-off, never persisted: the reveal in main.dart blooms
  /// the incoming palette out of the pill the resident actually touched.
  /// Stamped as well as stored, so a switch that resolves to the palette
  /// already on screen (Light → System on a light phone) can never leave a
  /// stale origin lying around for a later OS-driven change to pick up.
  Offset? _themeSwitchOrigin;
  DateTime? _themeSwitchAt;

  int get textScaleIndex => _textScaleIndex;
  double get textScale => textScaleSteps[_textScaleIndex];
  String get textScaleLabel => textScaleLabels[_textScaleIndex];

  /// Persisted and surfaced in the UI from Phase 3 onward; kept here now
  /// so the settings page can ship the control in one piece later.
  ThemeMode get themeMode => _themeMode;

  /// Reads saved preferences. Never throws: a missing or corrupt value
  /// simply leaves the defaults in place.
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final index = prefs.getInt(_kTextScale);
      if (index != null && index >= 0 && index < textScaleSteps.length) {
        _textScaleIndex = index;
      }
      _themeMode = _themeModeFromName(prefs.getString(_kThemeMode));
    } catch (_) {
      // Storage unavailable (first run on a locked profile, web quota, …).
      // Defaults are already set; nothing to recover.
    }
    notifyListeners();
  }

  /// Applies immediately (every dependent rebuilds) and saves in the
  /// background — the UI must never wait on disk to show a new size.
  void setTextScaleIndex(int index) {
    if (index == _textScaleIndex || index < 0 || index >= textScaleSteps.length) {
      return;
    }
    _textScaleIndex = index;
    notifyListeners();
    _persist(_kTextScale, _textScaleIndex);
  }

  void setThemeMode(ThemeMode mode, {Offset? origin}) {
    if (mode == _themeMode) return;
    _themeMode = mode;
    _themeSwitchOrigin = origin;
    _themeSwitchAt = origin == null ? null : DateTime.now();
    notifyListeners();
    _persist(_kThemeMode, mode.name);
  }

  /// Hands the reveal the tap point behind the latest appearance change.
  ///
  /// Read-once: consuming keeps one tap from replaying on a later, unrelated
  /// palette change. Returns null when the change did not come from a tap (an
  /// OS light/dark flip while following the system) or when the origin is too
  /// old to belong to what is happening on screen right now.
  Offset? takeThemeSwitchOrigin() {
    final origin = _themeSwitchOrigin;
    final at = _themeSwitchAt;
    _themeSwitchOrigin = null;
    _themeSwitchAt = null;
    if (origin == null || at == null) return null;
    if (DateTime.now().difference(at) > const Duration(milliseconds: 1500)) {
      return null;
    }
    return origin;
  }

  Future<void> _persist(String key, Object value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (value is int) {
        await prefs.setInt(key, value);
      } else {
        await prefs.setString(key, value as String);
      }
    } catch (_) {
      // The choice still applies for this run; it just won't survive a
      // restart. Failing a tap over an unwritable prefs store would be
      // worse than forgetting the setting.
    }
  }

  static ThemeMode _themeModeFromName(String? name) {
    switch (name) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  /// The scaler handed to the root MediaQuery override.
  ///
  /// Composes the resident's in-app step with the device's own font-size
  /// accessibility setting instead of replacing it: an OS setting of
  /// 1.15x plus "Large" (1.15x) is 1.32x, not 1.15x. The system factor is
  /// probed at the app's body size (13px) because the platform scaler may
  /// be non-linear; sampling where most of the copy actually lives keeps
  /// the composition faithful for the text that matters.
  TextScaler textScalerFor(BuildContext context) {
    const probeSize = 13.0;
    final system = MediaQuery.textScalerOf(context).scale(probeSize) / probeSize;
    final total = (textScale * system).clamp(_minTotalScale, _maxTotalScale);
    return TextScaler.linear(total);
  }
}

/// Makes [AppSettings] reachable from any screen without threading it
/// through five constructors (main → root → app → profile → settings).
/// An InheritedNotifier, so dependents rebuild on every change.
class AppSettingsScope extends InheritedNotifier<AppSettings> {
  const AppSettingsScope({
    super.key,
    required AppSettings settings,
    required super.child,
  }) : super(notifier: settings);

  static AppSettings of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppSettingsScope>();
    assert(scope != null, 'AppSettingsScope is missing above this widget.');
    return scope!.notifier!;
  }
}
