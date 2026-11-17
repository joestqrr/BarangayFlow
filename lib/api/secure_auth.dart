// Models for the IT 107 secure auth API (`/api/secure/*`).
// Kept separate from AuthSession so screens can parse config and challenges
// without knowing the HTTP details.

class AuthQuestion {
  const AuthQuestion({required this.key, required this.text});

  final int key;
  final String text;

  factory AuthQuestion.fromJson(Map<String, dynamic> json) => AuthQuestion(
        key: (json['key'] as num?)?.toInt() ?? 0,
        text: json['text'] as String? ?? '',
      );
}

class SecureConfig {
  const SecureConfig({
    required this.systemName,
    required this.privacyVersion,
    required this.minUsername,
    required this.maxUsername,
    required this.minPassword,
    required this.maxPassword,
    required this.maxName,
    required this.idleTimeoutMinutes,
    required this.otpExpiryMinutes,
    required this.recaptchaSiteKey,
    required this.recaptchaEnabled,
    required this.questions,
    required this.civilStatusOptions,
    required this.purokOptions,
    required this.nameExtensionOptions,
  });

  final String systemName;
  final String privacyVersion;
  final int minUsername;
  final int maxUsername;
  final int minPassword;
  final int maxPassword;
  final int maxName;
  final int idleTimeoutMinutes;
  final int otpExpiryMinutes;
  final String recaptchaSiteKey;
  final bool recaptchaEnabled;
  final List<AuthQuestion> questions;
  final List<String> civilStatusOptions;
  final List<String> purokOptions;
  final List<String> nameExtensionOptions;

  factory SecureConfig.fromJson(Map<String, dynamic> json) {
    List<String> strings(String key) =>
        (json[key] as List? ?? const [])
            .whereType<String>()
            .toList(growable: false);
    return SecureConfig(
      systemName: json['system_name'] as String? ?? 'BarangayFlow',
      privacyVersion: json['privacy_version'] as String? ?? 'privacy-2026-11',
      minUsername: (json['min_username'] as num?)?.toInt() ?? 6,
      maxUsername: (json['max_username'] as num?)?.toInt() ?? 18,
      minPassword: (json['min_password'] as num?)?.toInt() ?? 10,
      maxPassword: (json['max_password'] as num?)?.toInt() ?? 64,
      maxName: (json['max_name'] as num?)?.toInt() ?? 22,
      idleTimeoutMinutes: (json['idle_timeout_minutes'] as num?)?.toInt() ?? 8,
      otpExpiryMinutes: (json['otp_expiry_minutes'] as num?)?.toInt() ?? 5,
      recaptchaSiteKey: json['recaptcha_site_key'] as String? ?? '',
      recaptchaEnabled: json['recaptcha_enabled'] as bool? ?? false,
      questions: (json['auth_questions'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => AuthQuestion.fromJson(Map<String, dynamic>.from(e)))
          .toList(growable: false),
      civilStatusOptions: strings('civil_status_options'),
      purokOptions: strings('purok_options'),
      nameExtensionOptions: strings('name_extension_options'),
    );
  }

  /// The same seed values the API serves, used when the config request fails
  /// so the sign-in screen still renders offline. The server remains
  /// authoritative for every validation and limit.
  factory SecureConfig.defaults() => const SecureConfig(
        systemName: 'BarangayFlow',
        privacyVersion: 'privacy-2026-11',
        minUsername: 6,
        maxUsername: 18,
        minPassword: 10,
        maxPassword: 64,
        maxName: 22,
        idleTimeoutMinutes: 8,
        otpExpiryMinutes: 5,
        recaptchaSiteKey: '',
        recaptchaEnabled: false,
        questions: [
          AuthQuestion(
            key: 3,
            text: 'Who was your favorite teacher in high school?',
          ),
          AuthQuestion(key: 6, text: 'What was the first song you learned by heart?'),
          AuthQuestion(key: 8, text: 'What dish did you cook for the first time?'),
        ],
        civilStatusOptions: ['Single', 'Married', 'Widowed', 'Separated'],
        purokOptions: [
          'Purok 1',
          'Purok 2',
          'Purok 3',
          'Purok 4',
          'Purok 5',
          'Purok 6',
          'Purok 7',
        ],
        nameExtensionOptions: ['Jr.', 'Sr.', 'I', 'II', 'III', 'IV', 'IX', 'X'],
      );
}

class OtpChallenge {
  const OtpChallenge({
    required this.challenge,
    required this.purpose,
    required this.email,
    required this.expiresInMinutes,
    required this.resendAfterSeconds,
    this.deliveryFailed = false,
    this.idNumber,
  });

  final String challenge;
  final String purpose;
  final String email;
  final int expiresInMinutes;
  final int resendAfterSeconds;
  final bool deliveryFailed;

  /// Barangay resident number, present only on a registration challenge where
  /// the app issued one.
  final String? idNumber;

  factory OtpChallenge.fromJson(Map<String, dynamic> json) {
    final idNumber = (json['id_number'] as String?)?.trim() ?? '';
    return OtpChallenge(
      challenge: json['challenge'] as String? ?? '',
      purpose: json['purpose'] as String? ?? '',
      email: json['email'] as String? ?? '',
      expiresInMinutes: (json['expires_in_minutes'] as num?)?.toInt() ?? 5,
      resendAfterSeconds:
          (json['resend_after_seconds'] as num?)?.toInt() ?? 60,
      deliveryFailed: json['delivery_failed'] as bool? ?? false,
      idNumber: idNumber.isEmpty ? null : idNumber,
    );
  }
}

class ResetGrant {
  const ResetGrant({
    required this.token,
    required this.username,
    required this.expiresInMinutes,
  });

  final String token;
  final String username;
  final int expiresInMinutes;

  factory ResetGrant.fromJson(Map<String, dynamic> json) => ResetGrant(
        token: json['reset_token'] as String? ?? '',
        username: json['username'] as String? ?? '',
        expiresInMinutes: (json['expires_in_minutes'] as num?)?.toInt() ?? 10,
      );
}
