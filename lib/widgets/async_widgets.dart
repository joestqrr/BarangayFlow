// Async states + status chip — exact Figma `.status-chip` classes.
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';
import 'common.dart';

class LoadError extends StatelessWidget {
  const LoadError({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      // Center (not just centered children): shrink-wrapping ancestors
      // such as Panel's start-aligned Column would otherwise pin the whole
      // block to the left. Center expands to the available width anywhere.
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(16)),
              child: Icon(Icons.cloud_off_outlined, size: 30, color: c.primary),
            ),
            const SizedBox(height: 12),
            Text(message,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted, height: 1.6)),
            const SizedBox(height: 12),
            FlowButton(label: 'Try again', secondary: true, onTap: onRetry),
          ],
        ),
      ),
    );
  }
}

/// The vocabulary for the three ways a list can be empty.
///
/// The same moment used to speak in four voices — "No requests match this
/// filter.", "No residents match this search.", "Nothing here right now.",
/// "Queue is clear. Nice work." — so a resident saw one sentence on My
/// Requests and a different one on the staff queue for the identical
/// situation. One sentence per situation, everywhere:
///
///  * [noMatch]      — a search or filter is narrowing and nothing matched.
///    Always paired with a way out of the filter (never a dead end).
///  * [nothingYet]   — the list is genuinely empty: nothing has been created
///    yet. Paired with the action that starts the task, when there is one.
///  * [emptyPage]    — a page of an otherwise non-empty list has no rows.
class EmptyCopy {
  const EmptyCopy._();

  static const noMatch = 'Nothing matches your search or filters.';
  static const nothingYet = 'Nothing here yet.';
  static const emptyPage = 'Nothing on this page.';

  /// The recovery action on a filtered miss. Pick the one that names the
  /// controls the screen actually has.
  static const clearSearchAndFilters = 'Clear search and filters';
  static const clearSearch = 'Clear search';
  static const clearFilters = 'Clear filters';
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text, this.action});
  final IconData icon;
  final String text;

  /// Optional call-to-action rendered under the text — usually a
  /// [FigmaTextButton] pointing the user at the screen that starts the
  /// task, so an empty screen offers a next step instead of a dead end.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      // Center (not just centered children): shrink-wrapping ancestors
      // such as Panel's start-aligned Column would otherwise pin the whole
      // block to the left. Center expands to the available width anywhere.
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 62,
              height: 62,
              decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(16)),
              child: Icon(icon, size: 30, color: c.primary),
            ),
            const SizedBox(height: 12),
            Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted, height: 1.6)),
            ?action,
          ],
        ),
      ),
    )
        .animate()
        .fadeIn(duration: 450.ms, curve: AppTokens.ease)
        .moveY(begin: 10, end: 0, duration: 450.ms, curve: AppTokens.ease);
  }
}

class LoadingDots extends StatelessWidget {
  const LoadingDots({super.key});
  @override
  Widget build(BuildContext context) {
    // Delayed so a quick fetch never flashes the spinner.
    return DelayedLoading(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
            child: CircularProgressIndicator(
                color: AppColors.of(context).primary, strokeWidth: 2.5)),
      ),
    );
  }
}

/// `.status-chip` + `.status-{key}` — 9px/800, radius 999, pad 6/10.
///
/// Every status also renders a distinct icon so the status is readable
/// without relying on color alone (colorblind users, WCAG 1.4.1). The
/// glyph set mirrors `status_timeline.dart`'s `stageIcons`.
class ApiStatusChip extends StatelessWidget {
  const ApiStatusChip(this.status, {super.key, this.label});

  /// Canonical status key — drives the colour and the glyph.
  final String status;

  /// What the barangay calls it (Phase C). Falls back to [status], so an
  /// unconfigured barangay renders exactly as before.
  final String? label;

  String get _text {
    final custom = label?.trim();
    return (custom == null || custom.isEmpty) ? status : custom;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    Color fg;
    Color bg;
    bool outlined = false;
    // Every status renders a glyph — see the switch below. Non-nullable:
    // no branch is allowed to skip it.
    IconData icon;
    // Colorblind-safe: EVERY status carries a distinct glyph so color is
    // never the only channel (WCAG 1.4.1). Icons mirror the timeline's
    // `stageIcons` map so the chip and the pipeline timeline tell the
    // same story with the same vocabulary.
    switch (status) {
      case 'Submitted':
        fg = c.primary;
        bg = c.primarySoft;
        icon = Icons.send_outlined;
        break;
      case 'Under Review':
        fg = c.orange;
        bg = c.orangeSoft;
        icon = Icons.search;
        break;
      case 'Processing':
        fg = c.orange;
        bg = c.orangeSoft;
        icon = Icons.autorenew;
        break;
      case 'Needs Correction':
        fg = c.orange;
        bg = c.surface;
        outlined = true;
        icon = Icons.priority_high;
        break;
      case 'Ready for Pickup':
        fg = c.green;
        bg = c.greenSoft;
        icon = Icons.inventory_2_outlined;
        break;
      case 'Completed':
        fg = c.green;
        bg = c.greenSoft;
        icon = Icons.check_circle_outline;
        break;
      // Client-side draft states. These never come from the API: they mean
      // "saved on this device, not received by the server yet".
      case 'Waiting for internet':
        fg = c.bannerFg;
        bg = c.orangeSoft;
        icon = Icons.cloud_off_outlined;
        break;
      case 'Not sent':
        fg = c.red;
        bg = c.redSoft;
        icon = Icons.error_outline;
        break;
      // Terminal exception states — each gets its own glyph (all red, so
      // the icon is the differentiator). The timeline's stageIcons map
      // uses the same pair for these labels.
      case 'Rejected':
        fg = c.red;
        bg = c.redSoft;
        icon = Icons.block;
        break;
      case 'Cancelled':
        fg = c.red;
        bg = c.redSoft;
        icon = Icons.cancel_outlined;
        break;
      // Anything unknown from the API — ✕, matching the timeline's
      // blocked-state fallback.
      default:
        fg = c.red;
        bg = c.redSoft;
        icon = Icons.close;
    }
    return Semantics(
      // The chip is ONE semantic unit — "Status: Processing". Without
      // excludeSemantics the inner Text would be announced a second time;
      // the color and any glyph are visual reinforcement only.
      label: 'Status: $_text',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: outlined ? Border.all(color: fg) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: fg),
            const SizedBox(width: 3),
            // Flexible so long statuses ellipsis instead of overflowing
            // narrow table cells.
            //
            // Badge device: the ONE deliberate w800 at small size — status is
            // the most-scanned element in every list, and the live-refresh
            // tests scope chips by this weight (11px w800 vs filter 11px w700).
            Flexible(
              child: Text(_text,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppTokens.fsMeta, fontWeight: FontWeight.w800, color: fg, height: 1)),
            ),
          ],
        ),
      ),
    );
  }
}
