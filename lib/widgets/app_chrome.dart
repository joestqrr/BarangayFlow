// Site-wide footer: the copyright statement the handout asks for.
//
// This used to draw a header too (system name plus upper-right links). That
// strip is gone by request, so the chrome now only contributes the footer and
// leaves the page background untouched.
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class AppChrome extends StatelessWidget {
  const AppChrome({
    super.key,
    required this.systemName,
    required this.child,
    this.copyrightYear = 2026,
  });

  /// The approved system name (the handout's "prospect name").
  final String systemName;

  final Widget child;
  final int copyrightYear;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return ColoredBox(
      color: c.canvas,
      child: Column(
        // Stretch, not the Column default of center: a centred child sizes to
        // its own content, which left the footer only as wide as the copyright
        // line instead of spanning the page.
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: child),
          // Material ancestor required: this footer sits beside the page body,
          // outside the Scaffold the child draws, so without one Flutter falls
          // back to the WidgetsApp default text style and every glyph gets the
          // yellow double underline.
          //
          // Type.transparency, so it supplies that text style and paints
          // nothing: a filled Material here drew a rectangle of its own whose
          // edges showed against the page as a sharp band behind the text
          // (most visible in dark mode). The ColoredBox above already paints
          // the background, so the footer needs no surface of its own.
          Material(
            type: MaterialType.transparency,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
              child: Text(
                '© $copyrightYear $systemName. All rights reserved.',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, color: c.muted),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
