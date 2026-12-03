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

/// One kind of government ID and the shape its number is printed in.
///
/// `groups` is what the field uses to hyphenate as the resident types
/// (`[4, 4, 4, 4]` -> `1234-5678-9012-3456`); an empty list means the number is
/// alphanumeric and is typed as printed, with no grouping. `pattern` is the
/// server's own rule, sent along so the client can show the same message
/// without a second copy of the catalogue.
class GovernmentIdType {
  const GovernmentIdType({
    required this.key,
    required this.label,
    required this.numberLabel,
    required this.hint,
    required this.pattern,
    required this.note,
    this.groups = const [],
    this.uppercase = false,
  });

  final String key;
  final String label;

  /// What the number is actually called on that card, used as the field label
  /// and in error messages ("PhilHealth Number", "Passport Number").
  final String numberLabel;
  final String hint;

  /// Regex source, e.g. `^\d{4}-\d{4}-\d{4}-\d{4}$`.
  final String pattern;
  final String note;
  final List<int> groups;
  final bool uppercase;

  bool get isNumeric => groups.isNotEmpty;

  int get digitCount => groups.fold(0, (sum, group) => sum + group);

  RegExp get regExp => RegExp(pattern);

  factory GovernmentIdType.fromJson(Map<String, dynamic> json) =>
      GovernmentIdType(
        key: json['key'] as String? ?? '',
        label: json['label'] as String? ?? '',
        numberLabel: json['number_label'] as String? ?? 'Government ID Number',
        hint: json['hint'] as String? ?? '',
        pattern: json['pattern'] as String? ?? r'^.+$',
        note: json['note'] as String? ?? '',
        groups: (json['groups'] as List? ?? const [])
            .whereType<num>()
            .map((group) => group.toInt())
            .where((group) => group > 0)
            .toList(growable: false),
        uppercase: json['uppercase'] as bool? ?? false,
      );
}

/// One rung of the progressive lockout (section 8.3).
///
/// The sign-in screen needs the whole ladder, not just the first rung: past the
/// third failure the account is not locked, so a meter that stops at the first
/// threshold reads "3 of 3 — 0 tries left" while the resident still has tries.
class LockoutTier {
  const LockoutTier({required this.failures, required this.seconds});

  /// Consecutive failures that trip this lock.
  final int failures;

  /// How long the lock lasts.
  final int seconds;

  factory LockoutTier.fromJson(Map<String, dynamic> json) => LockoutTier(
        failures: (json['failures'] as num?)?.toInt() ?? 0,
        seconds: (json['seconds'] as num?)?.toInt() ?? 0,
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
    required this.idleTimeoutSeconds,
    required this.maxLoginAttempts,
    required this.lockoutTiers,
    required this.otpExpiryMinutes,
    required this.recaptchaSiteKey,
    required this.recaptchaEnabled,
    required this.questions,
    required this.civilStatusOptions,
    required this.purokOptions,
    required this.nameExtensionOptions,
    required this.governmentIdTypes,
  });

  final String systemName;
  final String privacyVersion;
  final int minUsername;
  final int maxUsername;
  final int minPassword;
  final int maxPassword;
  final int maxName;
  final int idleTimeoutSeconds;

  /// Failed sign-ins that trip the first lockout (3). Shown under the field as
  /// "attempt 2 of 3" so the limit is visible before anyone reaches it.
  final int maxLoginAttempts;

  /// The whole progressive ladder, in ascending failure order. The meter uses
  /// it to say which rung the resident is on once the first lock has passed.
  final List<LockoutTier> lockoutTiers;

  /// The rung a given failure count sits on, or null before the first one.
  LockoutTier? tierFor(int failures) {
    LockoutTier? hit;
    for (final tier in lockoutTiers) {
      if (failures >= tier.failures) hit = tier;
    }
    return hit;
  }

  /// The failure count that trips the *next* lock after [failures], or null
  /// when the ladder is exhausted and the longest lock simply repeats.
  int? nextLockAt(int failures) {
    for (final tier in lockoutTiers) {
      if (failures < tier.failures) return tier.failures;
    }
    return null;
  }

  /// How long the *next* lock will last. Past the last rung the longest lock
  /// repeats, which is what the warning needs to promise.
  int? nextLockSeconds(int failures) {
    for (final tier in lockoutTiers) {
      if (failures < tier.failures) return tier.seconds;
    }
    return lockoutTiers.isEmpty ? null : lockoutTiers.last.seconds;
  }

  final int otpExpiryMinutes;
  final String recaptchaSiteKey;
  final bool recaptchaEnabled;
  final List<AuthQuestion> questions;
  final List<String> civilStatusOptions;
  final List<String> purokOptions;
  final List<String> nameExtensionOptions;

  /// The government IDs a barangay desk accepts, in display order. The server
  /// owns both the labels and the number patterns; the client only formats.
  final List<GovernmentIdType> governmentIdTypes;

  GovernmentIdType? governmentIdType(String? key) {
    for (final type in governmentIdTypes) {
      if (type.key == key) return type;
    }
    return null;
  }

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
      idleTimeoutSeconds: (json['idle_timeout_seconds'] as num?)?.toInt() ?? 10,
      maxLoginAttempts: (json['max_login_attempts'] as num?)?.toInt() ?? 3,
      lockoutTiers: (json['lockout_tiers'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => LockoutTier.fromJson(Map<String, dynamic>.from(e)))
          .where((tier) => tier.failures > 0)
          .toList(growable: false),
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
      governmentIdTypes: (json['government_id_types'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => GovernmentIdType.fromJson(Map<String, dynamic>.from(e)))
          .where((type) => type.key.isNotEmpty)
          .toList(growable: false),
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
        idleTimeoutSeconds: 10,
        maxLoginAttempts: 3,
        lockoutTiers: [
          LockoutTier(failures: 3, seconds: 18),
          LockoutTier(failures: 6, seconds: 36),
          LockoutTier(failures: 9, seconds: 72),
        ],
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
        nameExtensionOptions: ['Jr.', 'Sr.'],
        governmentIdTypes: [
          GovernmentIdType(
            key: 'philsys',
            label: 'PhilSys / National ID',
            numberLabel: 'PhilSys Card Number',
            hint: '0000-0000-0000-0000',
            groups: [4, 4, 4, 4],
            pattern: r'^\d{4}-\d{4}-\d{4}-\d{4}$',
            note: 'The 16-digit number printed on the front of your PhilID or ePhilID.',
          ),
          GovernmentIdType(
            key: 'umid',
            label: 'UMID (SSS / GSIS)',
            numberLabel: 'UMID CRN',
            hint: '0000-0000000-0',
            groups: [4, 7, 1],
            pattern: r'^\d{4}-\d{7}-\d$',
            note: 'The 12-digit CRN on the card — not your 10-digit SSS number.',
          ),
          GovernmentIdType(
            key: 'philhealth',
            label: 'PhilHealth ID',
            numberLabel: 'PhilHealth Number',
            hint: '00-000000000-0',
            groups: [2, 9, 1],
            pattern: r'^\d{2}-\d{9}-\d$',
            note: 'The 12-digit number on your PhilHealth ID or Member Data Record.',
          ),
          GovernmentIdType(
            key: 'tin',
            label: 'TIN (BIR)',
            numberLabel: 'TIN',
            hint: '000-000-000',
            groups: [3, 3, 3],
            pattern: r'^\d{3}-\d{3}-\d{3}$',
            note: '9 digits. Leave out the 5-digit branch code.',
          ),
          GovernmentIdType(
            key: 'drivers_license',
            label: "Driver's License (LTO)",
            numberLabel: "Driver's License Number",
            hint: 'N01-23-456789',
            pattern: r'^[A-Za-z0-9]{3}-\d{2}-\d{6}$',
            uppercase: true,
            note: 'Letters and numbers, printed as three groups.',
          ),
          GovernmentIdType(
            key: 'passport',
            label: 'Philippine Passport',
            numberLabel: 'Passport Number',
            hint: 'P1234567A',
            pattern: r'^(?:[A-Za-z]{2}\d{7}|[A-Za-z]\d{7}[A-Za-z])$',
            uppercase: true,
            note: '9 characters, on the data page of your passport.',
          ),
          GovernmentIdType(
            key: 'senior_citizen',
            label: 'Senior Citizen ID',
            numberLabel: 'Senior Citizen ID Number',
            hint: 'As printed on your OSCA ID',
            pattern: r'^[A-Za-z0-9][A-Za-z0-9\- ]{3,29}$',
            note: 'Issued by your city or municipality; copy it as printed.',
          ),
          GovernmentIdType(
            key: 'pwd',
            label: 'PWD ID',
            numberLabel: 'PWD ID Number',
            hint: 'As printed on your PWD ID',
            pattern: r'^[A-Za-z0-9][A-Za-z0-9\- ]{3,29}$',
            note: 'Issued by your city or municipality; copy it as printed.',
          ),
          GovernmentIdType(
            key: 'other',
            label: 'Other government ID',
            numberLabel: 'Government ID Number',
            hint: 'As printed on your ID',
            pattern: r'^[A-Za-z0-9][A-Za-z0-9\- ]{3,29}$',
            note: "Voter's ID, postal ID, PRC ID, or any other government-issued ID.",
          ),
        ],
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
  });

  final String challenge;
  final String purpose;
  final String email;
  final int expiresInMinutes;
  final int resendAfterSeconds;
  final bool deliveryFailed;

  factory OtpChallenge.fromJson(Map<String, dynamic> json) => OtpChallenge(
        challenge: json['challenge'] as String? ?? '',
        purpose: json['purpose'] as String? ?? '',
        email: json['email'] as String? ?? '',
        expiresInMinutes: (json['expires_in_minutes'] as num?)?.toInt() ?? 5,
        resendAfterSeconds:
            (json['resend_after_seconds'] as num?)?.toInt() ?? 60,
        deliveryFailed: json['delivery_failed'] as bool? ?? false,
      );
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
