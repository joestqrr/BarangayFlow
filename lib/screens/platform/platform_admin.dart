// Platform (super_admin) shell — Phase A placeholder.
//
// A `super_admin` has no barangay by design, so the staff dashboard has no
// tenant to show. Phase A ships a safe, explicit screen instead of an empty
// barangay dashboard; platform onboarding arrives in a later phase.
import 'package:flutter/material.dart';

import '../../api/auth_session.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/common.dart';

class PlatformAdminScreen extends StatelessWidget {
  const PlatformAdminScreen({super.key, required this.session});

  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final email = session.user?['email'] as String? ?? '';
    return Scaffold(
      backgroundColor: c.canvas,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(AppTokens.radiusCard),
                  border: Border.all(color: c.border),
                  boxShadow: AppTokens.shadowSm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const FlowLogo(),
                    const SizedBox(height: 20),
                    const Eyebrow('Platform'),
                    Text(
                      'Platform administration is not yet available',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: 10),
                    const BarangayBadge(),
                    const SizedBox(height: 10),
                    Text(
                      'You are signed in as a platform administrator. Barangay '
                      'tools are not shown for this role because a platform '
                      'account does not belong to a barangay. City and platform '
                      'onboarding screens arrive in a later phase.',
                      style: TextStyle(
                        fontSize: AppTokens.fsBody,
                        height: 1.45,
                        color: c.muted,
                      ),
                    ),
                    if (email.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Text(email,
                          style: TextStyle(
                              fontSize: AppTokens.fsSmall,
                              fontWeight: FontWeight.w700,
                              color: c.inkSoft)),
                    ],
                    const SizedBox(height: 24),
                    FlowButton(
                      label: 'Sign out',
                      full: true,
                      secondary: true,
                      icon: Icons.logout,
                      onTap: () => session.signOut(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
