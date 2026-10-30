// Pull-to-refresh chrome.
//
// One widget, used by every pull surface in the app (resident Home, My
// Requests, the staff queue) so a pull looks and feels the same everywhere:
// Material's indicator — it already animates from the drag, spins while the
// reload runs, and dismisses itself — painted in the app's palette instead of
// default Flutter blue-on-white.
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Material's pull-to-refresh, painted in the app's palette.
///
/// Same gesture and timing as [RefreshIndicator] — only the chrome changes:
/// brand arc, card-coloured puck, thinner stroke, and a tighter lift so it
/// sits under the headers instead of floating mid-page.
///
/// The child must be an overscrollable viewport; Home gets one that has zero
/// scroll extent, so the page still never scrolls while the drag is reported.
class BrandRefreshIndicator extends StatelessWidget {
  const BrandRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.child,
    this.semanticsLabel = 'Refreshing',
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return RefreshIndicator(
      onRefresh: onRefresh,
      color: c.primary,
      backgroundColor: c.surface,
      strokeWidth: 2.4,
      elevation: 1,
      displacement: 44,
      semanticsLabel: semanticsLabel,
      child: child,
    );
  }
}
