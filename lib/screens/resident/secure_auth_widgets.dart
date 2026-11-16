// Shared widgets for the IT 107 secure auth screens.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/secure_auth.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/recaptcha.dart';

/// Label + input, with the label above the box (handout 3.3) and the error
/// directly under that field.
class AuthField extends StatelessWidget {
  const AuthField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.required = false,
    this.optional = false,
    this.errorText,
    this.helperText,
    this.keyboardType,
    this.obscure = false,
    this.suffix,
    this.onChanged,
    this.readOnly = false,
    this.maxLength,
    this.inputFormatters,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final bool required;
  final bool optional;
  final String? errorText;
  final String? helperText;
  final TextInputType? keyboardType;
  final bool obscure;
  final Widget? suffix;
  final ValueChanged<String>? onChanged;
  final bool readOnly;
  final int? maxLength;
  final List<TextInputFormatter>? inputFormatters;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FieldLabel(label: label, required: required, optional: optional),
          const SizedBox(height: 7),
          TextField(
            controller: controller,
            keyboardType: keyboardType,
            obscureText: obscure,
            readOnly: readOnly,
            onChanged: onChanged,
            maxLength: maxLength,
            inputFormatters: inputFormatters,
            decoration: InputDecoration(
              hintText: hint,
              errorText: errorText,
              helperText: helperText,
              counterText: '',
              suffixIcon: suffix,
            ),
          ),
        ],
      ),
    );
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel({
    super.key,
    required this.label,
    this.required = false,
    this.optional = false,
  });

  final String label;
  final bool required;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return RichText(
      text: TextSpan(
        style: TextStyle(
          fontSize: AppTokens.fsSmall,
          fontWeight: FontWeight.w700,
          color: c.inkSoft,
          fontFamily: DefaultTextStyle.of(context).style.fontFamily,
        ),
        children: [
          TextSpan(text: label),
          if (required)
            TextSpan(
              text: ' *',
              style: TextStyle(color: c.red, fontWeight: FontWeight.w800),
            ),
          if (optional)
            TextSpan(
              text: '  optional',
              style: TextStyle(color: c.red, fontWeight: FontWeight.w400),
            ),
        ],
      ),
    );
  }
}

class AuthDropdown extends StatelessWidget {
  const AuthDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.errorText,
    this.required = false,
    this.optional = false,
    this.hint = 'Select an option',
  });

  final String label;
  final String? value;
  final List<String> options;
  final ValueChanged<String?> onChanged;
  final String? errorText;
  final bool required;
  final bool optional;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final selected = options.contains(value) ? value : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          FieldLabel(label: label, required: required, optional: optional),
          const SizedBox(height: 7),
          DropdownButtonFormField<String>(
            initialValue: selected,
            isExpanded: true,
            decoration: InputDecoration(hintText: hint, errorText: errorText),
            items: [
              for (final option in options)
                DropdownMenuItem<String>(value: option, child: Text(option)),
            ],
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class ErrorBanner extends StatelessWidget {
  const ErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.redSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, color: c.red, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.red),
            ),
          ),
        ],
      ),
    );
  }
}

class SuccessBanner extends StatelessWidget {
  const SuccessBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.greenSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.check_circle_outline, color: c.green, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.green),
            ),
          ),
        ],
      ),
    );
  }
}

String passwordStrength(String password, int minLength) {
  if (password.length < minLength) return 'Weak';
  final classes = [
    password.contains(RegExp(r'[a-z]')),
    password.contains(RegExp(r'[A-Z]')),
    password.contains(RegExp(r'[0-9]')),
    password.contains(RegExp(r'[^A-Za-z0-9]')),
  ].where((value) => value).length;
  if (password.length >= 12 && classes == 4) return 'Strong';
  if (classes >= 3) return 'Medium';
  return 'Weak';
}

class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({
    super.key,
    required this.password,
    required this.minLength,
  });

  final String password;
  final int minLength;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    if (password.isEmpty) return const SizedBox.shrink();
    final strength = passwordStrength(password, minLength);
    final color = switch (strength) {
      'Strong' => c.green,
      'Medium' => c.orange,
      _ => c.red,
    };
    final filled = switch (strength) {
      'Strong' => 3,
      'Medium' => 2,
      _ => 1,
    };
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 14),
      child: Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            Expanded(
              child: Container(
                height: 6,
                decoration: BoxDecoration(
                  color: i < filled ? color : c.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            if (i < 2) const SizedBox(width: 5),
          ],
          const SizedBox(width: 10),
          Text(
            strength,
            style: TextStyle(
              fontSize: AppTokens.fsSmall,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class CaptchaSection extends StatefulWidget {
  const CaptchaSection({
    super.key,
    required this.config,
    required this.baseUrl,
    required this.onToken,
    this.errorText,
  });

  final SecureConfig config;
  final String baseUrl;
  final ValueChanged<String?> onToken;
  final String? errorText;

  @override
  State<CaptchaSection> createState() => _CaptchaSectionState();
}

class _CaptchaSectionState extends State<CaptchaSection> {
  bool _checked = false;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const FieldLabel(label: 'CAPTCHA', required: true),
          const SizedBox(height: 7),
          if (widget.config.recaptchaEnabled)
            RecaptchaBox(
              siteKey: widget.config.recaptchaSiteKey,
              baseUrl: widget.baseUrl,
              onToken: widget.onToken,
            )
          else
            Container(
              decoration: BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: widget.errorText == null ? c.border : c.red,
                ),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  value: _checked,
                  onChanged: (value) {
                    setState(() => _checked = value ?? false);
                    widget.onToken(_checked ? 'dev' : null);
                  },
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    "I'm not a robot",
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Checked on the server as well.',
                    style: TextStyle(fontSize: 11),
                  ),
                ),
              ),
            ),
          if (widget.errorText != null) ...[
            const SizedBox(height: 5),
            Text(
              widget.errorText!,
              style: TextStyle(fontSize: 11, color: c.red),
            ),
          ],
        ],
      ),
    );
  }
}
