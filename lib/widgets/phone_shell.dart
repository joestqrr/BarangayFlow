// Phone shell + headers + bottom nav copied from prototype CSS.
import 'package:flutter/material.dart';
import '../theme/app_tokens.dart';
import 'common.dart';

class PhoneShell extends StatelessWidget {
  const PhoneShell({super.key, required this.child, this.bottomNav});
  final Widget child;
  final Widget? bottomNav;
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 390,
        height: 800,
        decoration: BoxDecoration(
          color: const Color(0xFFFAF9F7),
          borderRadius: BorderRadius.circular(46),
          border: Border.all(color: const Color(0xFF242238), width: 8),
          boxShadow: [
            BoxShadow(
              color: AppTokens.primaryDark.withValues(alpha: 0.20),
              blurRadius: 90,
              offset: const Offset(0, 40),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            Positioned.fill(
              child: Column(
                children: [
                  Expanded(child: child),
                  bottomNav ?? const SizedBox.shrink(),
                ],
              ),
            ),
            // Notch
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  width: 112,
                  height: 23,
                  decoration: const BoxDecoration(
                    color: Color(0xFF242238),
                    borderRadius: BorderRadius.only(
                      bottomLeft: Radius.circular(16),
                      bottomRight: Radius.circular(16),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MobileHeader extends StatelessWidget {
  const MobileHeader({
    super.key,
    this.title,
    this.back = false,
    this.onBack,
    this.onNotifications,
  });
  final String? title;
  final bool back;
  final VoidCallback? onBack;
  final VoidCallback? onNotifications;
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 72,
      padding: const EdgeInsets.fromLTRB(18, 17, 18, 9),
      decoration: BoxDecoration(
        color: const Color(0xFFFAF9F7).withValues(alpha: 0.9),
        border: const Border(bottom: BorderSide(color: Colors.transparent)),
      ),
      child: Row(
        children: [
          if (back)
            _squareBtn(Icons.arrow_back, onBack)
          else
            const FlowLogo(),
          Expanded(
            child: title == null
                ? const SizedBox()
                : Text(
                    title!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
          if (onNotifications != null)
            Stack(
              children: [
                _squareBtn(Icons.notifications_outlined, onNotifications),
                Positioned(
                  right: 7,
                  top: 7,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: AppTokens.red,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                  ),
                ),
              ],
            )
          else
            const SizedBox(width: 38),
        ],
      ),
    );
  }

  Widget _squareBtn(IconData icon, VoidCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(13),
          boxShadow: [
            BoxShadow(
              color: AppTokens.primaryDark.withValues(alpha: 0.07),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Icon(icon, size: 22, color: AppTokens.ink),
      ),
    );
  }
}

class ResidentBottomNav extends StatelessWidget {
  const ResidentBottomNav({
    super.key,
    required this.active,
    required this.onNavigate,
  });
  final String active;
  final ValueChanged<String> onNavigate;
  @override
  Widget build(BuildContext context) {
    Widget item(String key, IconData icon, String label) {
      final isActive = active == key;
      return Expanded(
        child: GestureDetector(
          onTap: () => onNavigate(key),
          behavior: HitTestBehavior.opaque,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 22,
                color: isActive ? AppTokens.primary : const Color(0xFF86909A),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: isActive ? AppTokens.primary : const Color(0xFF86909A),
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      height: 70,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTokens.primaryDark.withValues(alpha: 0.14),
            blurRadius: 30,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: [
          item('home', Icons.home, 'Home'),
          item('requests', Icons.description_outlined, 'My Requests'),
          item('profile', Icons.person_outline, 'Profile'),
        ],
      ),
    );
  }
}
