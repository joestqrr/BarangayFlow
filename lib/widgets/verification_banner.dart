// The home-screen nudge that says "we need your ID before you can file".
//
// Kept as a dumb widget on purpose: it renders whatever the server said and
// decides nothing. The gate itself lives in `services/verification.gate_allows`
// on the server, and the CTA check in `resident_home.dart` only mirrors it so
// the resident does not walk into a 403.
import 'package:flutter/material.dart';

import '../api/verification.dart';
import '../theme/app_colors.dart';
import '../theme/app_tokens.dart';

class VerificationBanner extends StatelessWidget {
  const VerificationBanner({
    super.key,
    required this.summary,
    required this.onTap,
    this.dismissible = false,
    this.onDismiss,
  });

  final VerificationSummary summary;
  final VoidCallback onTap;

  /// Verified residents can wave the banner away for the session; unverified
  /// ones cannot, because the action behind it is required.
  final bool dismissible;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final blocking = summary.blocksRequests;
    final accent = blocking ? c.red : c.green;
    final soft = blocking ? c.redSoft : c.greenSoft;
    final title = switch (summary.status) {
      'needs_resubmission' => 'Your ID needs another look',
      'rejected' => 'Your identity check was not approved',
      'expired' => 'Your identity check expired',
      'pending_review' => 'Your ID is with barangay staff',
      'verified' => 'Your identity is verified',
      _ => summary.registeredId != null
          ? 'One photo of your ID is still needed'
          : 'Verify your identity to file requests',
    };
    final body = switch (summary.status) {
      'needs_resubmission' || 'rejected' || 'expired' =>
        summary.reason ?? 'Open the check to see what to send next.',
      'pending_review' => 'New requests unlock once staff approve it.',
      'verified' => 'Thanks — staff can now match your requests to you.',
      _ => summary.registeredId != null
          ? 'Your registration ID is on file. Attach a photo of it to finish verification.'
          : 'Send one government ID to unlock new requests.',
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  blocking ? Icons.badge_outlined : Icons.verified_outlined,
                  size: 22,
                  color: accent,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppTokens.ink,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        body,
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.35,
                          color: c.muted,
                        ),
                      ),
                      if (summary.status != 'verified') ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Text(
                              blocking ? 'Verify now' : 'View status',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                            Icon(Icons.arrow_forward_rounded,
                                size: 15, color: accent),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (dismissible)
                  IconButton(
                    onPressed: onDismiss,
                    icon: Icon(Icons.close_rounded, size: 18, color: c.muted),
                    tooltip: 'Hide',
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The "you cannot file yet" refusal, shown when a resident taps a service
/// tile while the gate would refuse the submission.
class VerificationNotice extends StatelessWidget {
  const VerificationNotice({super.key, required this.message, this.action});

  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: c.surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lock_outline_rounded, size: 18, color: c.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12.5, height: 1.4, color: c.ink),
            ),
          ),
          if (action != null) ...[const SizedBox(width: 8), action!],
        ],
      ),
    );
  }
}