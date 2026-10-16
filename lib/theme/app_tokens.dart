// Exact copy of prototype final tokens (src/index.css override block).
// NOTE: User-approved Figma export overrides Master Context blue/white
// with soft-minimalist purple + peach accent. Recorded here, docs/design.md
// to be updated on approval.
import 'package:flutter/material.dart';

class AppTokens {
  static const primary = Color(0xFF5146D8);
  static const primaryDark = Color(0xFF362E98);
  static const primarySoft = Color(0xFFEEECFF);
  static const accent = Color(0xFFFF7547);
  static const accentSoft = Color(0xFFFFF0E9);
  static const surface = Color(0xFFFFFFFF);
  static const ink = Color(0xFF25233A);
  static const muted = Color(0xFF777486);
  static const border = Color(0xFFEBE9EE);
  static const canvas = Color(0xFFF7F5F1);
  static const green = Color(0xFF288963);
  static const greenSoft = Color(0xFFE9F7F0);
  static const orange = Color(0xFFD96332);
  static const orangeSoft = Color(0xFFFFF0E7);
  static const red = Color(0xFFCB4B61);
  static const redSoft = Color(0xFFFFEBEF);

  static const radiusCard = 20.0;
  static const radiusBtn = 13.0;

  static ThemeData theme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      primary: primary,
      secondary: accent,
      surface: surface,
      error: red,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: canvas,
      fontFamily: 'Inter',
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        foregroundColor: ink,
        elevation: 0,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          minimumSize: const Size(0, 43),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusBtn),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFF33465A),
          minimumSize: const Size(0, 43),
          side: const BorderSide(color: border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radiusBtn),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE3E0E8)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFE3E0E8)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        hintStyle: const TextStyle(fontSize: 13, color: muted),
        labelStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Color(0xFF344255),
        ),
      ),
    );
  }
}
