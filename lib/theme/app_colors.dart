// Semantic colour roles, resolved by brightness.
//
// Why this exists: the app shipped with one light palette in static consts
// (AppTokens), so every screen hardcoded "white card on warm canvas". A
// dark mode needs those *roles* to be swappable, not the literals.
//
// Usage:
//   final c = AppColors.of(context);   // reads Theme.of(context).brightness
//   Container(color: c.surface, ...)
//
// Reading through Theme.of() means every widget that uses a role already
// depends on the Theme inherited widget, so a theme switch rebuilds it —
// no manual listener, and it works inside dialogs, sheets and pushed
// routes without any extra plumbing.
//
// Shadows stay on AppTokens (a black shadow on a near-black canvas is
// invisible anyway); dark surfaces separate themselves by elevation, and
// the cards that need an edge already draw AppTokens.border → c.border.
import 'package:flutter/material.dart';

@immutable
class AppColors {
  const AppColors({
    required this.brightness,
    required this.canvas,
    required this.surface,
    required this.surfaceSoft,
    required this.surfaceAlt,
    required this.headerTint,
    required this.navTint,
    required this.ink,
    required this.inkSoft,
    required this.muted,
    required this.mutedSoft,
    required this.border,
    required this.borderSoft,
    required this.timelineLine,
    required this.timelineDot,
    required this.progressBg,
    required this.miniAvatarBg,
    required this.fieldBg,
    required this.filterBg,
    required this.chipBg,
    required this.iconBtnBg,
    required this.iconBtnFg,
    required this.thBg,
    required this.thFg,
    required this.navHover,
    required this.navHoverFg,
    required this.primary,
    required this.primaryFill,
    required this.primaryDark,
    required this.primarySoft,
    required this.accent,
    required this.accentSoft,
    required this.red,
    required this.redSoft,
    required this.redFill,
    required this.green,
    required this.greenSoft,
    required this.greenFill,
    required this.orange,
    required this.orangeSoft,
    required this.accentFill,
    required this.bannerFg,
    required this.bannerSub,
    required this.purpleSoft,
    required this.purple,
    required this.docBackBg,
    required this.docBackFg,
    required this.docFrontBg,
    required this.docFrontFg,
    required this.uploadBorder,
    required this.uploadBg,
    required this.focusRing,
    required this.focusRingSoft,
    required this.successHalo,
    required this.welcomeFrom,
    required this.welcomeTo,
    required this.welcomeEyebrow,
    required this.onBrand,
    required this.scrim,
  });

  final Brightness brightness;

  // ── Surfaces ───────────────────────────────────────────
  /// Page background behind every screen.
  final Color canvas;

  /// Cards, sheets, nav bars — anything that sits *on* the canvas.
  final Color surface;

  /// Recessed panels inside a card (preview boxes, inset rows).
  final Color surfaceSoft;

  /// Slightly-off card tone for table headers and grouped lists.
  final Color surfaceAlt;

  /// Blurred header backdrop, already alpha-composited.
  final Color headerTint;

  /// Blurred bottom-nav backdrop, already alpha-composited.
  final Color navTint;

  /// Dimmed backdrop behind modals.
  final Color scrim;

  // ── Text ───────────────────────────────────────────────
  final Color ink;
  final Color inkSoft;
  final Color muted;
  final Color mutedSoft;

  // ── Lines and fills ────────────────────────────────────
  final Color border;
  final Color borderSoft;
  final Color timelineLine;
  final Color timelineDot;
  final Color progressBg;
  final Color miniAvatarBg;
  final Color fieldBg;
  final Color filterBg;
  final Color chipBg;
  final Color iconBtnBg;
  final Color iconBtnFg;
  final Color thBg;
  final Color thFg;

  /// Hover tint for a navigation row (sidebar item, menu row).
  ///
  /// Deliberately NOT [primarySoft]: in light mode primarySoft *is* the
  /// selected pill, so a hovered row was pixel-identical to the active one —
  /// two items looked selected at once. Hover is a neutral, pointer-only
  /// affordance; brand colour is reserved for "this is the current page".
  final Color navHover;

  /// Foreground for a hovered nav row — stays neutral for the same reason.
  /// Hover only darkens text, it never paints it brand purple.
  final Color navHoverFg;

  // ── Brand ──────────────────────────────────────────────
  /// Interactive brand: icons, links, active states, accent text.
  final Color primary;

  /// Brand as a *fill* behind white text (primary buttons, brand chips).
  /// Split from [primary] because dark mode needs a light brand for text
  /// (deep indigo on near-black fails AA) and a deep one behind white.
  final Color primaryFill;

  /// Emphasised brand text that sits on [primarySoft].
  final Color primaryDark;
  final Color primarySoft;
  final Color accent;
  final Color accentSoft;

  // ── Status ─────────────────────────────────────────────
  final Color red;
  final Color redSoft;
  final Color green;
  final Color greenSoft;
  final Color orange;
  final Color orangeSoft;

  /// Status colours as a *fill* behind a white glyph (timeline dots). Same
  /// reasoning as [primaryFill]: in dark mode [red] and [accent] are pastels
  /// picked to read as text, and a white glyph on them would disappear.
  final Color redFill;
  final Color greenFill;
  final Color accentFill;
  final Color bannerFg;
  final Color bannerSub;
  final Color purpleSoft;

  /// Purple *ink* for glyphs drawn on [purpleSoft] — the Processing metric
  /// tile. The old raw `#7C3AED` was picked against the light lavender only and
  /// collapsed to 2.58:1 on dark purpleSoft.
  final Color purple;
  final Color successHalo;

  // ── Illustration / hero ────────────────────────────────
  final Color docBackBg;
  final Color docBackFg;

  /// The floating sheet in front of [docBackBg]. It is the focal element on
  /// the brand gradient, so it follows the theme instead of staying a fixed
  /// white: on a dark canvas a white sheet glares against the hero and hides
  /// the second document behind it.
  final Color docFrontBg;
  final Color docFrontFg;
  final Color uploadBorder;
  final Color uploadBg;
  final Color focusRing;
  final Color focusRingSoft;
  final Color welcomeFrom;
  final Color welcomeTo;
  final Color welcomeEyebrow;

  /// Text/icons on a brand-coloured fill (always white in both modes).
  final Color onBrand;

  static const light = AppColors(
    brightness: Brightness.light,
    canvas: Color(0xFFF6F5F1),
    surface: Color(0xFFFFFFFF),
    surfaceSoft: Color(0xFFF8F7F4),
    surfaceAlt: Color(0xFFFAF9F7),
    headerTint: Color(0xE6FBFAF8),
    navTint: Color(0xF0FFFFFF),
    scrim: Color(0xDBF6F5F1),
    ink: Color(0xFF1E293B),
    inkSoft: Color(0xFF334155),
    // WCAG AA: #475569 holds 6.6:1 on every tinted surface in the app.
    muted: Color(0xFF475569),
    mutedSoft: Color(0xFF5A6678),
    border: Color(0xFFE8E7E2),
    borderSoft: Color(0xCCE8E7E2),
    timelineLine: Color(0xFFE2E0DB),
    timelineDot: Color(0xFFD5D2CB),
    progressBg: Color(0xFFEFEEEB),
    miniAvatarBg: Color(0xFFEFEEEB),
    fieldBg: Color(0xFFF0EFEC),
    filterBg: Color(0xFFEBE9E4),
    chipBg: Color(0xFFECEAE6),
    iconBtnBg: Color(0xFFF0EFEC),
    iconBtnFg: Color(0xFF475569),
    thBg: Color(0xFFFAF9F7),
    thFg: Color(0xFF5A6678),
    // Neutral warm grey — reads as "pointer is here", never as "you are on
    // this page". Text darkens to ink instead of going brand purple.
    navHover: Color(0xFFF0EFEC),
    navHoverFg: Color(0xFF1E293B),
    primary: Color(0xFF4338CA),
    primaryFill: Color(0xFF4338CA),
    primaryDark: Color(0xFF312E81),
    // Soft fills are *surfaces* — a tinted pill, a status chip, an icon tile.
    // At #EEECFF the pill cleared the white card by 1.17:1, which reads as
    // "white with a hint of something": the shape disappeared in light mode
    // while the same role in dark (#262A4D on #181B22) stayed obvious. Every
    // soft role now has to clear its surface by >=1.2:1 or it isn't a fill.
    // Text on them still clears AA: primaryDark 8.7:1, muted 5.5:1.
    primarySoft: Color(0xFFE2DEFF),
    accent: Color(0xFFF97316),
    accentSoft: Color(0xFFFFF1E8),
    red: Color(0xFFBE123C),
    // Same rule as primarySoft. #FFF0F3 was 1.11:1 on the card, so the
    // "Cancel request" button and the error banners looked like bare text.
    // #FFE0E7 is 1.23:1, and `red` on it still clears AA at 5.1:1.
    // accentSoft / greenSoft are deliberately NOT deepened: orange and green
    // sit on them as *text* (4.3:1 / 4.5:1 already) and have no headroom.
    redSoft: Color(0xFFFFE0E7),
    redFill: Color(0xFFBE123C),
    green: Color(0xFF15803D),
    greenSoft: Color(0xFFEAF8EF),
    greenFill: Color(0xFF15803D),
    orange: Color(0xFFC2410C),
    orangeSoft: Color(0xFFFFF1E8),
    accentFill: Color(0xFFC2410C),
    bannerFg: Color(0xFF9A3412),
    bannerSub: Color(0xFFB45309),
    purpleSoft: Color(0xFFF2EDFF),
    purple: Color(0xFF7C3AED), // 4.9:1 on purpleSoft
    docBackBg: Color(0xFFD9D5FF),
    docBackFg: Color(0xFF7367E8),
    docFrontBg: Color(0xFFFFFFFF),
    docFrontFg: Color(0xFF4338CA),
    uploadBorder: Color(0xFFB8B5D8),
    uploadBg: Color(0xFFFAF9FF),
    focusRing: Color(0xFFA9A3FF),
    focusRingSoft: Color(0xFFB7B2F4),
    successHalo: Color(0xFFEFFDF3),
    welcomeFrom: Color(0xFF3830A3),
    welcomeTo: Color(0xFF5146D9),
    welcomeEyebrow: Color(0xFFFFC59F),
    onBrand: Color(0xFFFFFFFF),
  );

  /// Dark roles. The canvas is a neutral near-black (not pure #000 — pure
  /// black makes elevation invisible and smears on OLED); every text role
  /// was picked against the *card* surface (#181B22), which is the lighter
  /// of the two backgrounds, so contrast only improves on the canvas.
  static const dark = AppColors(
    brightness: Brightness.dark,
    canvas: Color(0xFF0E1015),
    surface: Color(0xFF181B22),
    surfaceSoft: Color(0xFF1F232C),
    surfaceAlt: Color(0xFF14171D),
    headerTint: Color(0xE60E1015),
    navTint: Color(0xF0181B22),
    scrim: Color(0xE60A0C10),
    ink: Color(0xFFE9ECF2), // 14.2:1 on surface
    inkSoft: Color(0xFFC7CEDA),
    muted: Color(0xFF9BA4B4), // 7.4:1 on surface
    mutedSoft: Color(0xFF8A93A3), // 4.9:1 on surface
    border: Color(0xFF2B303B),
    borderSoft: Color(0xCC2B303B),
    timelineLine: Color(0xFF2E333E),
    timelineDot: Color(0xFF3E4553),
    progressBg: Color(0xFF262B35),
    miniAvatarBg: Color(0xFF232833),
    fieldBg: Color(0xFF222731),
    filterBg: Color(0xFF1F242E),
    chipBg: Color(0xFF232833),
    iconBtnBg: Color(0xFF232833),
    iconBtnFg: Color(0xFFC3CAD6),
    thBg: Color(0xFF1C2028),
    thFg: Color(0xFF9AA3B2),
    // One step up from the surface: the row lifts under the cursor without
    // borrowing primarySoft, which stays the exclusive "selected" fill.
    navHover: Color(0xFF232833),
    navHoverFg: Color(0xFFE9ECF2),
    // Interactive brand has to be *lighter* than the surface to read; the
    // fill stays deep so white button text still clears AA.
    primary: Color(0xFF9B95FF), // 6.4:1 on surface
    primaryFill: Color(0xFF4F46E5), // white text: 6.4:1
    primaryDark: Color(0xFFC9C5FF),
    primarySoft: Color(0xFF262A4D),
    accent: Color(0xFFFB923C),
    accentSoft: Color(0xFF3A2618),
    red: Color(0xFFFF7A93),
    redSoft: Color(0xFF3A1A24),
    redFill: Color(0xFFB3123C),
    green: Color(0xFF4ADE80),
    greenSoft: Color(0xFF14291C),
    greenFill: Color(0xFF15803D),
    orange: Color(0xFFFDBA74),
    orangeSoft: Color(0xFF38241A),
    accentFill: Color(0xFFC2410C),
    bannerFg: Color(0xFFFDBA74),
    bannerSub: Color(0xFFF59E0B),
    purpleSoft: Color(0xFF2A2440),
    purple: Color(0xFFC4B5FD), // 8.0:1 on purpleSoft
    docBackBg: Color(0xFF2E2A55),
    docBackFg: Color(0xFFA9A2FF),
    // One step lighter than the back sheet: both are dark now, so the front
    // card needs the lift to stay a separate sheet instead of merging into
    // the one behind it.
    docFrontBg: Color(0xFF3B3572),
    docFrontFg: Color(0xFFCFC9FF),
    uploadBorder: Color(0xFF4A4A7A),
    uploadBg: Color(0xFF1D2030),
    focusRing: Color(0xFF8F88FF),
    focusRingSoft: Color(0xFF6E67D9),
    successHalo: Color(0xFF12261A),
    // The hero is a brand surface in both modes; it just lifts slightly so
    // it doesn't read as a black hole on a black canvas.
    welcomeFrom: Color(0xFF4A3FD0),
    welcomeTo: Color(0xFF6C5FF2),
    welcomeEyebrow: Color(0xFFFFC59F),
    onBrand: Color(0xFFFFFFFF),
  );

  static AppColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  @override
  bool operator ==(Object other) =>
      other is AppColors && other.brightness == brightness;

  @override
  int get hashCode => brightness.hashCode;
}
