import 'package:flutter/material.dart';

/// Non-web fallback. The IT 107 demo runs the Flutter web build, where the
/// real reCAPTCHA widget is used. On a phone build with reCAPTCHA enabled the
/// form stays disabled rather than sending a fake token the server rejects.
class RecaptchaBox extends StatelessWidget {
  const RecaptchaBox({
    super.key,
    required this.siteKey,
    required this.baseUrl,
    required this.onToken,
    this.height = 540,
  });

  final String siteKey;
  final String baseUrl;
  final ValueChanged<String?> onToken;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: double.infinity,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Theme.of(context).dividerColor),
      ),
      child: const Text(
        'The reCAPTCHA checkbox is available in the web build. '
        'Run BarangayFlow on Chrome for the demo.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 12),
      ),
    );
  }
}
