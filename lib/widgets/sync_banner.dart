// Persistent strip for the offline outbox.
//
// It sits above the bottom navigation so it never fights the blurred page
// headers, and it is the one place a resident can see that a request is
// saved-but-not-sent from any screen.
import 'package:flutter/material.dart';

import '../offline/offline_sync.dart';
import '../theme/app_tokens.dart';

class SyncBanner extends StatelessWidget {
  const SyncBanner({super.key, required this.sync, required this.onOpen});
  final OfflineSync sync;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final pending = sync.pendingCount;
    final failed = sync.failedCount;
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: AppTokens.ease,
      alignment: Alignment.bottomCenter,
      child: (pending == 0 && failed == 0)
          ? const SizedBox(width: double.infinity)
          : _strip(context, pending, failed),
    );
  }

  Widget _strip(BuildContext context, int pending, int failed) {
    final purelyFailed = pending == 0 && failed > 0;
    final title = purelyFailed
        ? (failed == 1
            ? '1 request couldn’t be sent.'
            : '$failed requests couldn’t be sent.')
        : (pending == 1
            ? '1 request waiting for internet.'
            : '$pending requests waiting for internet.');
    final attention =
        failed == 1 ? '1 needs your attention' : '$failed need your attention';
    final subtitle = sync.needsSignIn
        ? 'Session expired. Sign in again to send this request.'
        : purelyFailed
            ? 'Open it to review the problem and try again.'
            : (failed > 0
                ? 'They will be sent automatically. $attention.'
                : 'It will be sent automatically once you’re back online.');

    return GestureDetector(
      onTap: onOpen,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        decoration: const BoxDecoration(
          color: AppTokens.orangeSoft,
          border: Border(top: BorderSide(color: Color(0x33C2410C))),
        ),
        child: Row(
          children: [
            if (sync.isSyncing)
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTokens.orange,
                ),
              )
            else
              Icon(
                sync.needsSignIn
                    ? Icons.lock_outline
                    : (purelyFailed
                        ? Icons.error_outline
                        : Icons.cloud_off_outlined),
                size: 20,
                color: purelyFailed ? AppTokens.red : AppTokens.orange,
              ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppTokens.fsSmall,
                      fontWeight: FontWeight.w700,
                      color: purelyFailed ? AppTokens.red : AppTokens.bannerFg,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    sync.isSyncing ? 'Sending…' : subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: AppTokens.fsMeta,
                      color: AppTokens.bannerSub,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right, size: 18, color: AppTokens.bannerSub),
          ],
        ),
      ),
    );
  }
}
