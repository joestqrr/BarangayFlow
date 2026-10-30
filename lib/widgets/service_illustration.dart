// CSS-only hero illustration rebuilt with Flutter widgets.
// Matches prototype .service-illustration (floating document + person).
//
// The hex literals below are DELIBERATELY outside the token system, and this is
// the only place in lib/ where that is allowed for fills. This is artwork: a
// fixed palette (warm off-white paper, terracotta figure, gold star) copied
// from the prototype, drawn the same way in light and dark mode, over the hero
// gradient. An AppColors role would make it change with the theme, which would
// repaint the illustration — not recolor a surface. UI ink and fills everywhere
// else come from AppColors.of(context).
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../theme/app_tokens.dart';

class ServiceIllustration extends StatelessWidget {
  const ServiceIllustration({super.key});
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 125,
      height: 140,
      child: Stack(
        children: [
          Positioned(
            right: -13,
            top: 4,
            child: Container(
              width: 128,
              height: 128,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                ),
              ),
            ),
          ),
          Positioned(
            right: 7,
            top: 24,
            child: Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.06),
                  width: 10,
                ),
              ),
            ),
          ),
          // Document card
          Positioned(
            right: 8,
            top: 16,
            child:
                Container(
                      width: 69,
                      height: 87,
                      padding: const EdgeInsets.fromLTRB(11, 16, 11, 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFDFB),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0xFF191252,
                            ).withValues(alpha: 0.24),
                            blurRadius: 24,
                            offset: const Offset(0, 14),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          for (int i = 0; i < 3; i++)
                            Container(
                              height: 5,
                              margin: const EdgeInsets.only(top: 8),
                              decoration: BoxDecoration(
                                color: i == 2
                                    ? const Color(0xFFFFD1BC)
                                    : const Color(0xFFDDD9FF),
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                        ],
                      ),
                    )
                    .animate(onPlay: (c) => c.repeat(reverse: true))
                    .moveY(
                      begin: 0,
                      end: -6,
                      duration: 2000.ms,
                      curve: Curves.easeInOut,
                    ),
          ),
          // Seal
          const Positioned(
            right: 15,
            top: 5,
            child: CircleAvatar(
              radius: 15,
              backgroundColor: AppTokens.accent,
              child: Icon(Icons.verified, color: Colors.white, size: 18),
            ),
          ),
          // Person (simplified shapes)
          Positioned(
            left: 2,
            bottom: 5,
            child: SizedBox(
              width: 66,
              height: 96,
              child: Stack(
                children: [
                  Positioned(
                    left: 3,
                    bottom: 0,
                    child: Container(
                      width: 60,
                      height: 61,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF9D70),
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(29),
                          topRight: Radius.circular(29),
                          bottomLeft: Radius.circular(12),
                          bottomRight: Radius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    top: 4,
                    child: Container(
                      width: 35,
                      height: 39,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDAA7F),
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 14,
                    top: 0,
                    child: Container(
                      width: 38,
                      height: 24,
                      decoration: const BoxDecoration(
                        color: Color(0xFF332F4C),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(19),
                          topRight: Radius.circular(19),
                          bottomLeft: Radius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const Positioned(
            left: 4,
            top: 3,
            child: Icon(Icons.star, color: Color(0xFFFFD28A), size: 18),
          ),
          Positioned(
            right: -2,
            bottom: 14,
            child: Container(
              width: 25,
              height: 25,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check,
                color: AppTokens.primary,
                size: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
