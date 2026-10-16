// Shared small widgets copied from prototype (Button, TextField, StatusChip,
// Logo, Eyebrow, PersonaSwitch). Student-readable, one file.
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../data/mock_data.dart';
import '../theme/app_tokens.dart';

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    return Text(
      text.toUpperCase(),
      style: const TextStyle(
        color: AppTokens.primary,
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.0,
      ),
    );
  }
}

class FlowButton extends StatelessWidget {
  const FlowButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.secondary = false,
    this.ghost = false,
    this.danger = false,
    this.full = false,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool secondary;
  final bool ghost;
  final bool danger;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18),
          const SizedBox(width: 7),
        ],
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
      ],
    );
    final style = FilledButton.styleFrom(
      minimumSize: const Size(0, 43),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusBtn),
      ),
    );
    Widget btn;
    if (ghost) {
      btn = TextButton(onPressed: onTap, child: child);
    } else if (danger) {
      btn = FilledButton(
        onPressed: onTap,
        style: style.copyWith(
          backgroundColor: const WidgetStatePropertyAll(AppTokens.redSoft),
          foregroundColor: const WidgetStatePropertyAll(AppTokens.red),
        ),
        child: child,
      );
    } else if (secondary) {
      btn = OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 43),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTokens.radiusBtn),
          ),
        ),
        child: child,
      );
    } else {
      btn = FilledButton(onPressed: onTap, style: style, child: child);
    }
    if (full) return SizedBox(width: double.infinity, child: btn);
    return btn;
  }
}

class FlowField extends StatelessWidget {
  const FlowField({
    super.key,
    required this.label,
    this.hint,
    this.multiline = false,
    this.initial,
  });
  final String label;
  final String? hint;
  final bool multiline;
  final String? initial;
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Color(0xFF344255),
          ),
        ),
        const SizedBox(height: 7),
        TextFormField(
          initialValue: initial,
          maxLines: multiline ? 4 : 1,
          decoration: InputDecoration(hintText: hint),
        ),
      ],
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final ReqStatus status;
  @override
  Widget build(BuildContext context) {
    Color fg;
    Color bg;
    bool outlined = false;
    switch (status) {
      case ReqStatus.submitted:
        fg = AppTokens.primary;
        bg = AppTokens.primarySoft;
        break;
      case ReqStatus.underReview:
      case ReqStatus.processing:
        fg = AppTokens.orange;
        bg = AppTokens.orangeSoft;
        break;
      case ReqStatus.needsCorrection:
        fg = AppTokens.orange;
        bg = Colors.white;
        outlined = true;
        break;
      case ReqStatus.readyForPickup:
        fg = AppTokens.green;
        bg = AppTokens.greenSoft;
        break;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: outlined ? Border.all(color: fg) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (status == ReqStatus.needsCorrection)
            Icon(Icons.priority_high, size: 14, color: fg),
          Text(
            status.label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class FlowLogo extends StatelessWidget {
  const FlowLogo({super.key, this.compact = false});
  final bool compact;
  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Transform.rotate(
          angle: -0.05,
          child: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppTokens.primary,
              borderRadius: BorderRadius.circular(12),
              boxShadow: [
                BoxShadow(
                  color: AppTokens.primary.withValues(alpha: 0.25),
                  blurRadius: 14,
                  offset: const Offset(0, 7),
                ),
              ],
            ),
            child: const Icon(
              Icons.account_balance,
              color: Colors.white,
              size: 20,
            ),
          ),
        ),
        if (!compact) ...[
          const SizedBox(width: 9),
          const Text(
            'BarangayFlow',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: AppTokens.primaryDark,
              letterSpacing: -0.3,
            ),
          ),
        ],
      ],
    );
  }
}

class PersonaSwitch extends StatelessWidget {
  const PersonaSwitch({
    super.key,
    required this.persona,
    required this.onChange,
  });
  final String persona;
  final ValueChanged<String> onChange;
  @override
  Widget build(BuildContext context) {
    Widget tab(String key, IconData icon, String label) {
      final active = persona == key;
      return GestureDetector(
        onTap: () => onChange(key),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: active ? AppTokens.primarySoft : Colors.transparent,
            borderRadius: BorderRadius.circular(13),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: active ? AppTokens.primary : AppTokens.muted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: active ? AppTokens.primary : AppTokens.muted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white, width: 1),
        boxShadow: [
          BoxShadow(
            color: AppTokens.primaryDark.withValues(alpha: 0.12),
            blurRadius: 34,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          tab('resident', Icons.smartphone, 'Resident'),
          tab('staff', Icons.space_dashboard, 'Staff'),
        ],
      ),
    );
  }
}

/// Soft-rise entrance matching CSS `soft-rise` keyframe.
class SoftRise extends StatelessWidget {
  const SoftRise({super.key, required this.child, this.delay = Duration.zero});
  final Widget child;
  final Duration delay;
  @override
  Widget build(BuildContext context) {
    return child
        .animate()
        .fadeIn(duration: 380.ms, delay: delay)
        .moveY(begin: 10, end: 0, duration: 380.ms, delay: delay);
  }
}
