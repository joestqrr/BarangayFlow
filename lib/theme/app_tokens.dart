// Figma v2 tokens — C:\Users\Asus\Downloads\Build Prototype from File v2\src\index.css
// :root block copied 1:1, with deliberate WCAG AA deviations noted inline
// (muted, thFg — see contrast comments below). Previous blue/purple values retired.
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

class AppTokens {
  // ── Brand ──────────────────────────────────────────────
  static const primary = Color(0xFF4338CA);
  static const primaryDark = Color(0xFF312E81);
  static const primarySoft = Color(0xFFEEECFF);
  static const accent = Color(0xFFF97316);
  static const accentSoft = Color(0xFFFFF1E8);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceSoft = Color(0xFFF8F7F4);
  static const ink = Color(0xFF1E293B);
  // WCAG AA pass: the Figma muted (#64748B) is 4.16:1 on fieldBg and 4.10:1
  // on primarySoft — below the 4.5:1 floor for the 11-12px text that uses
  // it. Slate-600 (#475569) holds 6.6:1 on every tinted surface in the app.
  static const muted = Color(0xFF475569);
  static const border = Color(0xFFE8E7E2);
  static const canvas = Color(0xFFF6F5F1);
  static const green = Color(0xFF15803D);
  static const greenSoft = Color(0xFFEAF8EF);
  static const orange = Color(0xFFC2410C);
  static const orangeSoft = Color(0xFFFFF1E8);
  static const red = Color(0xFFBE123C);
  static const redSoft = Color(0xFFFFF0F3);
  static const purpleSoft = Color(0xFFF2EDFF);

  // ── Figma-only surfaces ────────────────────────────────
  static const fieldBg = Color(0xFFF0EFEC);
  static const filterBg = Color(0xFFEBE9E4);
  static const chipBg = Color(0xFFECEAE6);
  static const uploadBorder = Color(0xFFB8B5D8);
  static const uploadBg = Color(0xFFFAF9FF);
  static const focusRing = Color(0xFFA9A3FF);
  static const focusRingSoft = Color(0xFFB7B2F4);
  static const phoneFrame = Color(0xFF24243F);
  static const phoneBg = Color(0xFFFBFAF8);

  /// The cold-boot splash surface. This is the artwork's *own* background
  /// (layer "bg" in assets/lottie/barangayflow_splashFINAL WHITE.json), and
  /// the same colour the native launch window paints — see
  /// android/app/src/main/res/values/colors.xml (`splash_background`) and
  /// ios/Runner/Base.lproj/LaunchScreen.storyboard.
  ///
  /// Fixed surface, not a palette role: the splash artwork is white in both
  /// themes, so this must never follow [AppColors.canvas] (which is
  /// #F6F5F1 in light and near-black in dark). Using the palette role here
  /// put a visible tone step between the native window and the first Flutter
  /// frame, and a black band around the artwork in dark mode.
  static const splashBg = Color(0xFFFBFAF8);

  static const iconBtnBg = Color(0xFFF0EFEC);
  static const iconBtnFg = Color(0xFF475569);
  static const welcomeFrom = Color(0xFF3830A3);
  static const welcomeTo = Color(0xFF5146D9);
  static const welcomeEyebrow = Color(0xFFFFC59F);
  static const bannerFg = Color(0xFF9A3412);
  static const bannerSub = Color(0xFFB45309);
  static const docBackBg = Color(0xFFD9D5FF);
  static const docBackFg = Color(0xFF7367E8);
  static const timelineLine = Color(0xFFE2E0DB);
  static const timelineDot = Color(0xFFD5D2CB);
  static const thBg = Color(0xFFFAF9F7);
  // WCAG AA pass: #8B929D was 2.99:1 on thBg — unreadable for 10px uppercase
  // table headers. #5A6678 keeps the quiet feel at 5.5:1.
  static const thFg = Color(0xFF5A6678);
  static const miniAvatarBg = Color(0xFFEFEEEB);
  static const progressBg = Color(0xFFEFEEEB);
  static const successHalo = Color(0xFFEFFDF3);

  // ── Type scale (legibility pass) ───────────────────────
  // Single source of truth for text sizes on both surfaces.
  // The old 8–10px literals are retired: this is a civic app used by
  // residents of all ages, and sub-11px text fails practical readability
  // (and AA contrast margins on tinted surfaces).
  static const fsEyebrow = 10.0; // uppercase micro-labels, wide tracking
  static const fsMeta = 11.0; // dates, reference numbers, captions
  static const fsSmall = 12.0; // secondary text, labels, buttons, hints
  static const fsBody = 13.0; // body copy
  // Headings (14/15/16/18/23/25) stay contextual literals on purpose —
  // they are one-off display sizes, not a recurring scale step.

  // ── Touch targets ──────────────────────────────────────
  /// The smallest comfortable finger target (Apple HIG / Material / WCAG
  /// 2.5.5 floor). Anything a resident or staff member taps has to be at
  /// least this tall and wide — elderly hands are the audience here, and a
  /// 38px ✕ next to a 42px search field is a miss waiting to happen.
  static const minTapTarget = 44.0;

  // ── Radii (sm 14 / md 20 / lg 28) ──────────────────────
  static const radiusSm = 14.0;
  static const radiusMd = 20.0;
  static const radiusLg = 28.0;
  static const radiusBtn = 14.0;
  static const radiusCard = 20.0;

  // ── Motion ─────────────────────────────────────────────
  // --ease: cubic-bezier(.16, 1, .3, 1)
  static const ease = Cubic(0.16, 1.0, 0.3, 1.0);
  static const pageIn = Duration(milliseconds: 450);
  static const hoverDur = Duration(milliseconds: 280);
  static const pressDur = Duration(milliseconds: 140);

  // ── Shadows ────────────────────────────────────────────
  static List<BoxShadow> get shadowSm => [
        BoxShadow(
          color: const Color(0xFF1E293B).withValues(alpha: 0.16),
          blurRadius: 24,
          offset: const Offset(0, 8),
          spreadRadius: -12,
        ),
      ];
  static List<BoxShadow> get shadow => [
        BoxShadow(
          color: const Color(0xFF1E293B).withValues(alpha: 0.18),
          blurRadius: 45,
          offset: const Offset(0, 18),
          spreadRadius: -18,
        ),
        BoxShadow(
          color: const Color(0xFF1E293B).withValues(alpha: 0.04),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ];
  static List<BoxShadow> get shadowHover => [
        BoxShadow(
          color: const Color(0xFF4338CA).withValues(alpha: 0.22),
          blurRadius: 52,
          offset: const Offset(0, 24),
          spreadRadius: -18,
        ),
        BoxShadow(
          color: const Color(0xFF1E293B).withValues(alpha: 0.06),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
      ];

  static ThemeData theme() => _themeFor(AppColors.light);

  /// Dark counterpart. Same structure, same radii and type — only the
  /// colour roles come from [AppColors.dark].
  static ThemeData darkTheme() => _themeFor(AppColors.dark);

  static ThemeData _themeFor(AppColors c) {
    final base = ThemeData(useMaterial3: true, brightness: c.brightness);
    final text = GoogleFonts.plusJakartaSansTextTheme(base.textTheme);
    final scheme = ColorScheme.fromSeed(
      seedColor: c.primaryFill,
      brightness: c.brightness,
      primary: c.primaryFill,
      onPrimary: c.onBrand,
      secondary: c.accent,
      surface: c.surface,
      onSurface: c.ink,
      error: c.red,
    );
    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: c.canvas,
      canvasColor: c.canvas,
      dividerColor: c.border,
      textTheme: text.apply(bodyColor: c.ink, displayColor: c.ink),
      iconTheme: IconThemeData(color: c.iconBtnFg),
      appBarTheme: AppBarTheme(
        backgroundColor: c.surface,
        foregroundColor: c.ink,
        elevation: 0,
      ),
      // Material's own surfaces (dialogs, sheets, snack bars) have to follow
      // the palette too, or the first modal opened in dark mode flashes white.
      dialogTheme: DialogThemeData(backgroundColor: c.surface),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: c.surface),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.ink,
        contentTextStyle: TextStyle(
          color: c.canvas,
          fontSize: AppTokens.fsSmall,
          fontWeight: FontWeight.w600,
        ),
        behavior: SnackBarBehavior.floating,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.primaryFill,
          foregroundColor: c.onBrand,
          // Touch-target floor: 48px tall so every themed button clears the
          // WCAG 2.5.5 / Material guidance for primary pressables.
          minimumSize: const Size(0, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusBtn),
          ),
          textStyle: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
            fontSize: AppTokens.fsSmall,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.iconBtnFg,
          minimumSize: const Size(0, 48),
          side: BorderSide(color: c.border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusBtn),
          ),
          textStyle: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w800,
            fontSize: AppTokens.fsSmall,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: c.primary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: c.fieldBg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: c.focusRing, width: 1),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        hintStyle: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted),
        labelStyle: TextStyle(
          fontSize: AppTokens.fsSmall,
          fontWeight: FontWeight.w700,
          color: c.inkSoft,
        ),
      ),
    );
  }
}
