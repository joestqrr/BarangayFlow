// Resident Home — exact copy of prototype Home().
import 'package:flutter/material.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/phone_shell.dart';
import '../../widgets/service_illustration.dart';

class ResidentHome extends StatelessWidget {
  const ResidentHome({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;
  @override
  Widget build(BuildContext context) {
    final docs = [
      (Icons.verified_user_outlined, 'Barangay Clearance', 'Valid ID and proof of residency'),
      (Icons.home_outlined, 'Certificate of Residency', 'Valid ID and address confirmation'),
      (Icons.volunteer_activism_outlined, 'Certificate of Indigency', 'Valid ID and brief purpose'),
    ];
    return Column(
      children: [
        MobileHeader(onNotifications: () => onNavigate('notifications')),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: SoftRise(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Eyebrow('Good morning'),
                            Text('Hi, Maria',
                                style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
                            Text('Let\u2019s get things done with ease.',
                                style: TextStyle(fontSize: 13, color: AppTokens.muted)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE3E0FF),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                        alignment: Alignment.center,
                        child: const Text('MS',
                            style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppTokens.primaryDark)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Hero
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTokens.primary,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: AppTokens.primary.withValues(alpha: 0.2),
                          blurRadius: 30,
                          offset: const Offset(0, 18),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.bolt, size: 14, color: Color(0xFFFFD4A6)),
                                    SizedBox(width: 4),
                                    Text('Quick & easy',
                                        style: TextStyle(
                                            fontSize: 9,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white)),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text('Barangay services, right at your fingertips.',
                                  style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      height: 1.2)),
                              const SizedBox(height: 6),
                              const Text('Request, track, and pick up without the long wait.',
                                  style: TextStyle(
                                      fontSize: 10,
                                      color: Color(0xB8FFFFFF),
                                      height: 1.4)),
                              const SizedBox(height: 12),
                              GestureDetector(
                                onTap: () => onNavigate('requirements'),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFB28E),
                                    borderRadius: BorderRadius.circular(11),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text('Start a request',
                                          style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF5D2B14))),
                                      SizedBox(width: 5),
                                      Icon(Icons.arrow_forward, size: 14, color: Color(0xFF5D2B14)),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const ServiceIllustration(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  GestureDetector(
                    onTap: () => onNavigate('detail'),
                    child: Container(
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [
                          BoxShadow(
                            color: AppTokens.primaryDark.withValues(alpha: 0.08),
                            blurRadius: 24,
                            offset: const Offset(0, 9),
                          ),
                        ],
                      ),
                      child: const Row(
                        children: [
                          _BannerIcon(),
                          SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('1 request in progress',
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                                Text('Clearance \u00b7 Under Review',
                                    style: TextStyle(fontSize: 11, color: AppTokens.muted)),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right, color: AppTokens.muted),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text('Request a document',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const Text('Choose a document to get started',
                      style: TextStyle(fontSize: 12, color: AppTokens.muted)),
                  const SizedBox(height: 12),
                  Column(
                    children: [
                      for (final d in docs)
                        GestureDetector(
                          onTap: () => onNavigate('requirements'),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(19),
                              boxShadow: [
                                BoxShadow(
                                  color: AppTokens.primaryDark.withValues(alpha: 0.07),
                                  blurRadius: 24,
                                  offset: const Offset(0, 8),
                                ),
                              ],
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    color: AppTokens.primarySoft,
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Icon(d.$1, color: AppTokens.primary),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(d.$2,
                                          style: const TextStyle(
                                              fontSize: 14, fontWeight: FontWeight.w700)),
                                      Text(d.$3,
                                          style: const TextStyle(
                                              fontSize: 11, color: AppTokens.muted)),
                                      const SizedBox(height: 8),
                                      const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(
                                            child: Text('View requirements',
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: AppTokens.primary)),
                                          ),
                                          SizedBox(width: 3),
                                          Icon(Icons.arrow_forward,
                                              size: 14, color: AppTokens.primary),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1EFFF),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.help_outline, color: AppTokens.primary),
                        SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Need help?',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                              Text('See pickup guidelines and frequently asked questions.',
                                  style: TextStyle(fontSize: 11, color: AppTokens.muted)),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: AppTokens.muted),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BannerIcon extends StatelessWidget {
  const _BannerIcon();
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: AppTokens.accentSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Icon(Icons.schedule, color: AppTokens.accent),
    );
  }
}
