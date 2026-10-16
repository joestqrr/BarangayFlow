// Small shared async-state widgets: loading, error with retry, empty.
import 'package:flutter/material.dart';

import '../theme/app_tokens.dart';

class LoadError extends StatelessWidget {
  const LoadError({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          const Icon(Icons.cloud_off_outlined,
              size: 40, color: AppTokens.muted),
          const SizedBox(height: 12),
          Text(message,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppTokens.muted)),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Container(
            width: 62,
            height: 62,
            decoration: BoxDecoration(
              color: AppTokens.primarySoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, size: 30, color: AppTokens.primary),
          ),
          const SizedBox(height: 12),
          Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppTokens.muted)),
        ],
      ),
    );
  }
}

/// Status chip driven by API status strings (not the old mock enum).
class ApiStatusChip extends StatelessWidget {
  const ApiStatusChip(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    Color fg;
    Color bg;
    bool outlined = false;
    switch (status) {
      case 'Submitted':
        fg = AppTokens.primary;
        bg = AppTokens.primarySoft;
        break;
      case 'Under Review':
      case 'Processing':
        fg = AppTokens.orange;
        bg = AppTokens.orangeSoft;
        break;
      case 'Needs Correction':
        fg = AppTokens.orange;
        bg = Colors.white;
        outlined = true;
        break;
      case 'Ready for Pickup':
      case 'Completed':
        fg = AppTokens.green;
        bg = AppTokens.greenSoft;
        break;
      default:
        fg = AppTokens.red;
        bg = AppTokens.redSoft;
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
          if (status == 'Needs Correction')
            Icon(Icons.priority_high, size: 14, color: fg),
          Text(status,
              style: TextStyle(
                  fontSize: 10, fontWeight: FontWeight.w800, color: fg)),
        ],
      ),
    );
  }
}
