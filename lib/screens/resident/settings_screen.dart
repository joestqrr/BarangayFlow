// Settings sub-page — reached from Profile, sits above Log out.
//
// Text size and appearance. Both apply instantly and persist; there is no
// Save button, because there is nothing to lose by trying a setting.
import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_settings.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/phone_shell.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.onBack});
  final VoidCallback onBack;

  static const _appearanceLabels = ['System', 'Light', 'Dark'];

  @override
  Widget build(BuildContext context) {
    // Depend on the scope: the page (and its preview) rebuilds the instant
    // a step is picked, before the write to disk even starts.
    final settings = AppSettingsScope.of(context);
    final c = AppColors.of(context);

    return Column(
      children: [
        MobileHeader(title: 'Settings', back: true, onBack: onBack),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SoftRise(child: _textSizeCard(settings, c)),
                const SizedBox(height: 12),
                SoftRise(
                  delay: const Duration(milliseconds: 70),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      'Text size also follows your phone’s own accessibility '
                      'setting — the two are combined, not replaced.',
                      style: TextStyle(
                        fontSize: AppTokens.fsMeta,
                        color: c.muted,
                        height: 1.5,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                SoftRise(
                  delay: const Duration(milliseconds: 110),
                  child: _appearanceCard(settings, c),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _textSizeCard(AppSettings settings, AppColors c) {
    return _card(
      c,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader('Text size', settings.textScaleLabel, c),
          const SizedBox(height: 12),
          SegmentedControl(
            labels: AppSettings.textScaleLabels,
            selected: settings.textScaleIndex,
            semanticsPrefix: 'text size',
            onSelect: settings.setTextScaleIndex,
          ),
          const SizedBox(height: 12),
          _preview(c),
        ],
      ),
    );
  }

  Widget _appearanceCard(AppSettings settings, AppColors c) {
    return _card(
      c,
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader('Appearance', _appearanceLabels[settings.themeMode.index], c),
          const SizedBox(height: 12),
          SegmentedControl(
            labels: _appearanceLabels,
            selected: settings.themeMode.index,
            semanticsPrefix: 'appearance',
            // Origin-aware: the new palette blooms out of the pill that was
            // tapped (see ThemeReveal in main.dart).
            onSelectAt: (i, origin) =>
                settings.setThemeMode(ThemeMode.values[i], origin: origin),
          ),
          const SizedBox(height: 10),
          Text(
            settings.themeMode == ThemeMode.system
                ? 'Following your phone’s light or dark setting.'
                : 'Always ${settings.themeMode == ThemeMode.dark ? 'dark' : 'light'}, '
                    'whatever your phone is set to.',
            style: TextStyle(
              fontSize: AppTokens.fsMeta,
              color: c.muted,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(AppColors c, Widget child) => Container(
        padding: const EdgeInsets.fromLTRB(15, 15, 15, 15),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          boxShadow: AppTokens.shadowSm,
        ),
        child: child,
      );

  Widget _cardHeader(String title, String value, AppColors c) => Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: AppTokens.fsSmall,
                fontWeight: FontWeight.w800,
                color: c.ink,
              ),
            ),
          ),
          // The current choice is named next to the title so it is readable
          // without decoding which pill is lit.
          Text(
            value,
            style: TextStyle(
              fontSize: AppTokens.fsMeta,
              fontWeight: FontWeight.w600,
              color: c.muted,
            ),
          ),
        ],
      );

  /// Live sample, drawn in real app copy rather than lorem ipsum so the
  /// resident can judge the size against text they actually have to read.
  Widget _preview(AppColors c) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 13),
      decoration: BoxDecoration(
        color: c.surfaceSoft,
        borderRadius: BorderRadius.circular(AppTokens.radiusSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PREVIEW',
            style: TextStyle(
              fontSize: AppTokens.fsEyebrow,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: c.muted,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Barangay clearance applications are reviewed within three working days.',
            style: TextStyle(
              fontSize: AppTokens.fsBody,
              color: c.ink,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Ref no. BF-2026-0142 · Pending',
            style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted),
          ),
        ],
      ),
    );
  }
}
