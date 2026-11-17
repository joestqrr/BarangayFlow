// IT 107 secure resident auth: registration, two-step log-in, OTP, password
// recovery and the privacy notice. The legacy `auth_screens.dart` stays for
// the original product tests; this file is what `ResidentRoot` shows.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../api/contact_number.dart';
import '../../api/secure_auth.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/page_through.dart';
import '../../widgets/phone_shell.dart';
import '../../widgets/server_address.dart';
import 'secure_auth_widgets.dart';

class SecureAuthGate extends StatefulWidget {
  const SecureAuthGate({super.key, required this.session});

  final AuthSession session;

  @override
  State<SecureAuthGate> createState() => _SecureAuthGateState();
}

class _SecureAuthGateState extends State<SecureAuthGate> {
  SecureConfig? _config;
  String? _error;
  bool _loading = true;
  bool _showRegister = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final config = await widget.session.fetchSecureConfig();
      if (!mounted) return;
      setState(() {
        _config = config;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      // The API answered but the config request failed (for example during a
      // widget test or before the backend is up). Use the same seed defaults
      // rather than blocking the sign-in screen.
      setState(() {
        _config = SecureConfig.defaults();
        _error = e.message;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      // Keep the sign-in screen usable when the config request is offline;
      // the seed limits are local defaults, and the server still enforces
      // every rule on the actual request.
      setState(() {
        _config = SecureConfig.defaults();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const PhoneShell(
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_config == null) {
      return PhoneShell(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const FlowLogo(),
                const SizedBox(height: 24),
                ErrorBanner(message: _error ?? 'Could not load sign-in.'),
                FlowButton(label: 'Try again', full: true, onTap: _load),
              ],
            ),
          ),
        ),
      );
    }
    final config = _config!;
    return PhoneShell(
      child: PageThrough(
        tag: _showRegister ? 'secure-register' : 'secure-login',
        child: _showRegister
            ? SecureRegisterScreen(
                session: widget.session,
                config: config,
                onSwitch: () => setState(() => _showRegister = false),
              )
            : SecureLoginScreen(
                session: widget.session,
                config: config,
                onSwitch: () => setState(() => _showRegister = true),
              ),
      ),
    );
  }
}

class SecureLoginScreen extends StatefulWidget {
  const SecureLoginScreen({
    super.key,
    required this.session,
    required this.config,
    required this.onSwitch,
  });

  final AuthSession session;
  final SecureConfig config;
  final VoidCallback onSwitch;

  @override
  State<SecureLoginScreen> createState() => _SecureLoginScreenState();
}

class _SecureLoginScreenState extends State<SecureLoginScreen> {
  final username = TextEditingController();
  final password = TextEditingController();
  bool _obscure = true;
  bool _busy = false;
  String? _error;
  String? _captchaToken;
  String? _captchaError;
  int _failed = 0;
  int _lockRemaining = 0;
  Timer? _lockTimer;

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    _lockTimer?.cancel();
    super.dispose();
  }

  void _startLock(int seconds) {
    _lockTimer?.cancel();
    if (seconds <= 0) {
      setState(() => _lockRemaining = 0);
      return;
    }
    setState(() => _lockRemaining = seconds);
    _lockTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_lockRemaining <= 1) {
        timer.cancel();
        setState(() => _lockRemaining = 0);
      } else {
        setState(() => _lockRemaining -= 1);
      }
    });
  }

  Future<void> _signIn() async {
    if (_lockRemaining > 0) return;
    if (username.text.trim().isEmpty || password.text.isEmpty) {
      setState(() => _error = 'Username and password are required.');
      return;
    }
    if (widget.config.recaptchaEnabled &&
        (_captchaToken == null || _captchaToken!.isEmpty)) {
      setState(() => _captchaError = 'Please complete the CAPTCHA.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _captchaError = null;
    });
    try {
      final challenge = await widget.session.startLogin(
        username.text.trim(),
        password.text,
        _captchaToken,
      );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => OtpScreen(
            session: widget.session,
            challenge: challenge,
            title: 'Enter your log-in code',
            subtitle:
                'We sent a 6-digit code to ${challenge.email}. It expires in '
                '${challenge.expiresInMinutes} minutes.',
            verify: (code) =>
                widget.session.verifyLoginOtp(challenge.challenge, code),
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 423) {
        _startLock(e.retryAfter ?? 0);
      }
      setState(() {
        _failed += 1;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = 'Could not reach the server. Is the API running?',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final locked = _lockRemaining > 0;
    return ResponsiveAuthCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SoftRise(child: const FlowLogo()),
          const SizedBox(height: 22),
          const Eyebrow('Welcome back'),
          Text(
            'Sign in',
            style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
          ),
          Text(
            'Track your barangay requests with ease.',
            style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted),
          ),
          const SizedBox(height: 22),
          AuthField(
            controller: username,
            label: 'Username',
            hint: 'yourusername',
            required: true,
            keyboardType: TextInputType.text,
          ),
          AuthField(
            controller: password,
            label: 'Password',
            hint: 'Your password',
            required: true,
            obscure: _obscure,
            suffix: IconButton(
              tooltip: _obscure ? 'Show password' : 'Hide password',
              icon: Icon(
                _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
          if (locked)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: c.orangeSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Too many failed attempts. Try again in $_lockRemaining s.',
                style: TextStyle(
                  fontSize: AppTokens.fsSmall,
                  fontWeight: FontWeight.w700,
                  color: c.orange,
                ),
              ),
            ),
          CaptchaSection(
            config: widget.config,
            baseUrl: widget.session.authed().baseUrl,
            onToken: (token) => setState(() {
              _captchaToken = token;
              _captchaError = null;
            }),
            errorText: _captchaError,
          ),
          if (_error != null) ErrorBanner(message: _error!),
          const SizedBox(height: 4),
          Opacity(
            opacity: _busy || locked ? 0.55 : 1,
            child: FlowButton(
              label: 'Sign in',
              full: true,
              onTap: _busy || locked ? null : _signIn,
            ),
          ),
          if (_failed >= 3)
            Center(
              child: TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ForgotPasswordScreen(
                        session: widget.session,
                        config: widget.config,
                      ),
                    ),
                  );
                },
                child: Text(
                  'Forgot Password? Reset Here',
                  style: TextStyle(
                    fontSize: AppTokens.fsSmall,
                    fontWeight: FontWeight.w700,
                    color: c.primary,
                  ),
                ),
              ),
            ),
          Center(
            child: TextButton(
              onPressed: locked || _busy ? null : widget.onSwitch,
              child: Text(
                'No account yet? Create one',
                style: TextStyle(
                  fontSize: AppTokens.fsSmall,
                  fontWeight: FontWeight.w700,
                  color: locked ? c.muted : c.primary,
                ),
              ),
            ),
          ),
          const Center(child: ServerAddressLink()),
        ],
      ),
    );
  }
}

class OtpScreen extends StatefulWidget {
  const OtpScreen({
    super.key,
    required this.session,
    required this.challenge,
    required this.title,
    required this.subtitle,
    required this.verify,
    this.note,
  });

  final AuthSession session;
  final OtpChallenge challenge;
  final String title;
  final String subtitle;

  /// Optional highlight under the subtitle, e.g. the resident number the app
  /// issued during registration.
  final String? note;
  final Future<void> Function(String code) verify;

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  final code = TextEditingController();
  late OtpChallenge _challenge = widget.challenge;
  String? _error;
  bool _busy = false;
  int _seconds = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown(_challenge.resendAfterSeconds);
  }

  @override
  void dispose() {
    code.dispose();
    _timer?.cancel();
    super.dispose();
  }

  void _startCountdown(int seconds) {
    _timer?.cancel();
    setState(() => _seconds = seconds);
    if (seconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_seconds <= 1) {
        timer.cancel();
        setState(() => _seconds = 0);
      } else {
        setState(() => _seconds -= 1);
      }
    });
  }

  Future<void> _verify() async {
    final value = code.text.trim();
    if (value.length != 6) {
      setState(() => _error = 'Enter the 6-digit code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.verify(value);
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not verify the code. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await widget.session.resendOtp(_challenge.challenge);
      if (!mounted) return;
      setState(() => _challenge = next);
      _startCountdown(next.resendAfterSeconds);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not resend the code. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      body: SafeArea(
        child: ResponsiveAuthCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const FlowLogo(),
              const SizedBox(height: 22),
              const Eyebrow('One more step'),
              Text(
                widget.title,
                style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              Text(
                widget.subtitle,
                style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted),
              ),
              if (widget.note != null) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.primarySoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.badge_outlined,
                        size: 18,
                        color: c.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.note!,
                          style: TextStyle(
                            fontSize: AppTokens.fsSmall,
                            fontWeight: FontWeight.w600,
                            color: c.inkSoft,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              AuthField(
                controller: code,
                label: '6-digit code',
                hint: '000000',
                required: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
              ),
              if (_error != null) ErrorBanner(message: _error!),
              Opacity(
                opacity: _busy ? 0.55 : 1,
                child: FlowButton(
                  label: 'Verify',
                  full: true,
                  onTap: _busy ? null : _verify,
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: _busy || _seconds > 0 ? null : _resend,
                  child: Text(
                    _seconds > 0
                        ? 'Resend code in ${_seconds}s'
                        : 'Resend code',
                    style: TextStyle(
                      fontSize: AppTokens.fsSmall,
                      fontWeight: FontWeight.w700,
                      color: c.primary,
                    ),
                  ),
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(
                    'Start over',
                    style: TextStyle(
                      fontSize: AppTokens.fsSmall,
                      fontWeight: FontWeight.w600,
                      color: c.muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Registration
// ---------------------------------------------------------------------------

class SecureRegisterScreen extends StatefulWidget {
  const SecureRegisterScreen({
    super.key,
    required this.session,
    required this.config,
    required this.onSwitch,
  });

  final AuthSession session;
  final SecureConfig config;
  final VoidCallback onSwitch;

  @override
  State<SecureRegisterScreen> createState() => _SecureRegisterScreenState();
}

class _SecureRegisterScreenState extends State<SecureRegisterScreen> {
  final idNumber = TextEditingController();
  final firstName = TextEditingController();
  final middleName = TextEditingController();
  final familyName = TextEditingController();
  final birthdate = TextEditingController();
  final age = TextEditingController();
  final street = TextEditingController();
  final municipality = TextEditingController();
  final province = TextEditingController();
  final country = TextEditingController(text: 'Philippines');
  final zipCode = TextEditingController();
  final email = TextEditingController();
  final username = TextEditingController();
  final password = TextEditingController();
  final reEnterPassword = TextEditingController();
  final yearsOfResidency = TextEditingController();
  final governmentId = TextEditingController();
  final contactNumber = TextEditingController();
  final householdSize = TextEditingController();
  final website = TextEditingController();
  final answers = <int, TextEditingController>{};

  String? _nameExtension;
  String? _civilStatus;
  String? _purok;
  bool _consent = false;
  bool _busy = false;
  bool _obscurePassword = true;
  String? _error;
  String? _consentError;
  Map<String, String> _fieldErrors = {};

  List<Map<String, dynamic>> _openBarangays = const [];
  int? _barangayId;
  bool _loadingBarangays = true;
  String? _barangayError;

  String? _usernameMessage;
  Timer? _usernameDebounce;

  @override
  void initState() {
    super.initState();
    for (final question in widget.config.questions) {
      answers[question.key] = TextEditingController();
    }
    _loadBarangays();
  }

  @override
  void dispose() {
    for (final controller in [
      idNumber,
      firstName,
      middleName,
      familyName,
      birthdate,
      age,
      street,
      municipality,
      province,
      country,
      zipCode,
      email,
      username,
      password,
      reEnterPassword,
      yearsOfResidency,
      governmentId,
      contactNumber,
      householdSize,
      website,
    ]) {
      controller.dispose();
    }
    for (final controller in answers.values) {
      controller.dispose();
    }
    _usernameDebounce?.cancel();
    super.dispose();
  }

  String? _err(String field) => _fieldErrors[field];

  Future<void> _loadBarangays() async {
    setState(() {
      _loadingBarangays = true;
      _barangayError = null;
    });
    try {
      final body = await widget.session.authed().get('/api/barangays');
      final rows = (body['data'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final open = rows
          .where((b) => b['accepting_registrations'] == true)
          .toList()
        ..sort(
          (a, b) => (a['name'] as String).compareTo(b['name'] as String),
        );
      if (!mounted) return;
      setState(() {
        _openBarangays = open;
        _barangayId = open.isEmpty ? null : open.first['id'] as int;
        _loadingBarangays = false;
        if (open.isNotEmpty) _applyPlace(open.first);
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _barangayError = e.message;
        _loadingBarangays = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _barangayError = 'Could not load the barangay list.';
        _loadingBarangays = false;
      });
    }
  }

  /// "Poblacion 9" is a tenant name; the address's Barangay field follows the
  /// handout's letters-and-spaces rule, while `barangay_id` keeps the exact
  /// tenant.
  String _cleanBarangayName(String value) {
    final letters = value.replaceAll(RegExp(r'[^A-Za-z ]'), ' ');
    return letters.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  void _onBirthdateChanged(String _) {
    final parsed = DateTime.tryParse(birthdate.text.trim());
    if (parsed == null) {
      age.text = '';
      return;
    }
    final today = DateTime.now();
    var years = today.year - parsed.year;
    if (today.month < parsed.month ||
        (today.month == parsed.month && today.day < parsed.day)) {
      years -= 1;
    }
    age.text = '$years';
  }

  void _checkUsername(String value) {
    _usernameDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.length < widget.config.minUsername) {
      setState(() {
        _usernameMessage = null;
      });
      return;
    }
    _usernameDebounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final result = await widget.session.checkUsername(trimmed);
        if (!mounted) return;
        setState(() {
          _usernameMessage = result.message;
        });
      } catch (_) {
        // A failed availability check must not block registration; the
        // server still rejects a duplicate.
      }
    });
  }

  /// Final step: consent, then the one request the server validates. Field
  /// errors are re-opened on the step that owns the field, so a resident never
  /// has to hunt for the red text behind a "Next" button.
  Future<void> _submit() async {
    setState(() {
      _error = null;
      _consentError = null;
    });
    if (!_consent) {
      setState(
        () => _consentError =
            'You must agree to the Privacy Notice to register.',
      );
      return;
    }
    final normalizedContact = ContactNumber.normalize(contactNumber.text);

    final payload = <String, dynamic>{
      // Empty means "issue one for me"; the server assigns the next
      // YYYY-NNNN for the year and returns it with the OTP challenge.
      'id_number': _hasIdNumber ? idNumber.text.trim() : '',
      'assign_id_number': !_hasIdNumber,
      'first_name': firstName.text.trim(),
      'middle_name': middleName.text.trim(),
      'family_name': familyName.text.trim(),
      'name_extension': _nameExtension == 'None' ? '' : (_nameExtension ?? ''),
      'birthdate': birthdate.text.trim(),
      'street': street.text.trim(),
      // Derived from the barangay picker — the resident never retypes it.
      'barangay_name': _barangayNameValue,
      'municipality': municipality.text.trim(),
      'province': province.text.trim(),
      'country': country.text.trim(),
      'zip_code': zipCode.text.trim(),
      'email': email.text.trim(),
      'username': username.text.trim(),
      'password': password.text,
      're_enter_password': reEnterPassword.text,
      'civil_status': _civilStatus,
      'purok': _purok,
      'years_of_residency': yearsOfResidency.text.trim(),
      'government_id': governmentId.text.trim(),
      'contact_number': normalizedContact,
      'household_size': householdSize.text.trim(),
      'answers': {
        for (final question in widget.config.questions)
          '${question.key}': answers[question.key]?.text.trim() ?? '',
      },
      'consent': _consent,
      'consent_version': widget.config.privacyVersion,
      'barangay_id': _barangayId,
      'website': website.text,
    };

    setState(() => _busy = true);
    try {
      final challenge = await widget.session.startRegistration(payload);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => OtpScreen(
            session: widget.session,
            challenge: challenge,
            title: 'Verify your account',
            subtitle:
                'We sent a 6-digit code to ${challenge.email}. It expires in '
                '${challenge.expiresInMinutes} minutes.',
            verify: (code) => widget.session.verifyRegistrationOtp(
              challenge.challenge,
              code,
            ),
            note: challenge.idNumber == null
                ? null
                : 'Your barangay number is ${challenge.idNumber}. '
                    'Write it down — it is on your barangay record.',
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      final errors = Map<String, String>.from(e.errors);
      setState(() {
        _fieldErrors = errors;
        _consentError = errors['consent'];
        _error = errors.isEmpty ? e.message : 'Please fix the highlighted fields.';
        if (errors.isNotEmpty) {
          // Jump to the earliest step that has a problem.
          _step = errors.keys.map(_stepForField).reduce(
                (a, b) => a < b ? a : b,
              );
          if (errors.keys.any(_isPlaceField)) _showPlaceFields = true;
        }
      });
      _scrollToTop();
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = 'Could not reach the server. Is the API running?',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // -------------------------------------------------------------------------
  // Six short screens instead of one 23-field wall
  //
  // A single column asked an elderly resident to scroll past two dozen inputs,
  // remember where they were, and scroll back to fix a mistake. Each step now
  // holds one idea, the header says "Step N of 6", Back never clears a value,
  // and the last step shows everything before the account is created.
  // -------------------------------------------------------------------------
  static const int _stepCount = 6;
  static const List<String> _stepTitles = [
    'Your name',
    'Your details',
    'Where you live',
    'Contact and sign-in',
    'Security questions',
    'Review and consent',
  ];
  static const List<String> _stepBlurbs = [
    'Write your name the way it appears on your barangay record.',
    'These confirm who you are and that you live in this barangay.',
    'Pick your barangay first — the city and province fill in for you.',
    'This is how you sign in, and where your one-time codes are sent.',
    'Choose answers you will still remember next year.',
    'Check everything, then agree to the Privacy Notice.',
  ];

  /// Which step owns a field, used when the server rejects something.
  static const Set<String> _accountFields = {
    'email',
    'username',
    'password',
    're_enter_password',
    'contact_number',
  };
  static const Set<String> _addressFields = {
    'barangay_id',
    'barangay_name',
    'street',
    'municipality',
    'province',
    'country',
    'zip_code',
    'purok',
  };
  static const Set<String> _detailFields = {
    'civil_status',
    'government_id',
    'years_of_residency',
    'household_size',
  };

  int _step = 0;

  /// Almost nobody has a number yet: the barangay issues one on registration.
  /// The checkbox exists for walk-ins that already have a number from the hall.
  bool _hasIdNumber = false;

  /// The city/province block is filled from the barangay record. It only
  /// becomes three editable text fields when the data is missing, when the
  /// resident taps Edit, or when the server rejects one of them.
  bool _showPlaceFields = false;
  bool _placeEdited = false;

  /// Anchor for "scroll back to the top" after a step change.
  final GlobalKey _topKey = GlobalKey();

  int _stepForField(String field) {
    if (field.startsWith('answers.')) return 4;
    if (field == 'consent') return 5;
    if (_accountFields.contains(field)) return 3;
    if (_addressFields.contains(field)) return 2;
    if (_detailFields.contains(field)) return 1;
    return 0;
  }

  bool _isPlaceField(String field) =>
      field == 'municipality' || field == 'province' || field == 'country';

  String get _barangayNameValue {
    for (final barangay in _openBarangays) {
      if (barangay['id'] == _barangayId) {
        return _cleanBarangayName(barangay['name'] as String? ?? '');
      }
    }
    return '';
  }

  /// A barangay carries its city and province, so the resident never types
  /// them. A manual edit wins until they pick a different barangay.
  void _applyPlace(Map<String, dynamic> barangay) {
    if (_placeEdited) return;
    final city = (barangay['city_municipality'] as String?)?.trim() ?? '';
    final provinceName = (barangay['province'] as String?)?.trim() ?? '';
    if (city.isNotEmpty) municipality.text = city;
    if (provinceName.isNotEmpty) province.text = provinceName;
  }

  void _selectBarangay(int id) {
    Map<String, dynamic>? match;
    for (final barangay in _openBarangays) {
      if (barangay['id'] == id) {
        match = barangay;
        break;
      }
    }
    if (match == null) return;
    setState(() {
      _barangayId = id;
      _applyPlace(match!);
      _fieldErrors.remove('barangay_name');
      _barangayError = null;
    });
  }

  /// Tapping the field opens Google-free Flutter's calendar; typing is still
  /// allowed for anyone who prefers the keyboard. The age is derived, never
  /// asked for.
  Future<void> _pickBirthdate() async {
    final now = DateTime.now();
    final typed = DateTime.tryParse(birthdate.text.trim());
    final initial = typed != null && !typed.isAfter(now)
        ? typed
        : DateTime(now.year - 30, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: now,
      helpText: 'Select your birthdate',
    );
    if (picked == null || !mounted) return;
    final value = '${picked.year.toString().padLeft(4, '0')}-'
        '${picked.month.toString().padLeft(2, '0')}-'
        '${picked.day.toString().padLeft(2, '0')}';
    setState(() {
      birthdate.text = value;
      _onBirthdateChanged(value);
      _fieldErrors.remove('birthdate');
    });
  }

  void _scrollToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final anchor = _topKey.currentContext;
      if (anchor == null) return;
      Scrollable.ensureVisible(
        anchor,
        alignment: 0,
        duration: const Duration(milliseconds: 180),
      );
    });
  }

  void _goTo(int step) {
    setState(() => _step = step);
    _scrollToTop();
  }

  /// Required-shape checks for the current step only. The server stays
  /// authoritative; this exists so a resident is not walked five screens
  /// forward only to learn that a field on the first one was wrong.
  Map<String, String> _localErrors(int step) {
    final errors = <String, String>{};

    void required(String key, TextEditingController controller, String label) {
      if (controller.text.trim().isEmpty) {
        errors[key] = '$label is required.';
      }
    }

    bool matches(TextEditingController controller, RegExp pattern) =>
        pattern.hasMatch(controller.text.trim());

    switch (step) {
      case 0:
        if (_hasIdNumber) {
          required('id_number', idNumber, 'ID Number');
          if (idNumber.text.trim().isNotEmpty &&
              !matches(idNumber, RegExp(r'^\d{4}-\d{4}$'))) {
            errors['id_number'] = 'ID Number must follow the format xxxx-xxxx.';
          }
        }
        required('first_name', firstName, 'First Name');
        required('family_name', familyName, 'Family Name');
        final birth = birthdate.text.trim();
        if (birth.isEmpty) {
          errors['birthdate'] = 'Birthdate is required.';
        } else if (!matches(birthdate, RegExp(r'^\d{4}-\d{2}-\d{2}$')) ||
            DateTime.tryParse(birth) == null) {
          errors['birthdate'] = 'Birthdate must look like YYYY-MM-DD.';
        }
      case 1:
        if (_civilStatus == null) {
          errors['civil_status'] = 'Please select a valid civil status.';
        }
        required('government_id', governmentId, 'Government ID Number');
        if (governmentId.text.trim().isNotEmpty &&
            !matches(governmentId, RegExp(r'^\d{2}-\d{9}-\d$'))) {
          errors['government_id'] =
              'Government ID Number must follow the format xx-xxxxxxxxx-x.';
        }
        required('years_of_residency', yearsOfResidency, 'Years of Residency');
      case 2:
        if (_barangayId == null) {
          errors['barangay_name'] = 'Select your barangay.';
        }
        required('street', street, 'Purok / Street');
        if (_purok == null) {
          errors['purok'] = 'Purok / Zone is required.';
        }
        required('municipality', municipality, 'Municipality / City');
        required('province', province, 'Province');
        required('country', country, 'Country');
        required('zip_code', zipCode, 'ZIP Code');
        if (zipCode.text.trim().isNotEmpty &&
            !matches(zipCode, RegExp(r'^\d{4}$'))) {
          errors['zip_code'] = 'ZIP Code must be exactly 4 digits.';
        }
      case 3:
        required('email', email, 'Email');
        if (email.text.trim().isNotEmpty &&
            !matches(email, RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$'))) {
          errors['email'] = 'Please enter a valid email address.';
        }
        required('contact_number', contactNumber, 'Contact number');
        if (contactNumber.text.trim().isNotEmpty) {
          final normalized = ContactNumber.normalize(contactNumber.text);
          if (normalized == null || normalized.isEmpty) {
            errors['contact_number'] =
                'Contact number must be 11 digits and start with 09.';
          }
        }
        required('username', username, 'Username');
        if (password.text.isEmpty) {
          errors['password'] = 'Password is required.';
        } else if (password.text.length < widget.config.minPassword) {
          errors['password'] =
              'Password must be at least ${widget.config.minPassword} characters.';
        }
        if (reEnterPassword.text.isEmpty) {
          errors['re_enter_password'] = 'Re-enter Password is required.';
        } else if (password.text != reEnterPassword.text) {
          errors['re_enter_password'] = 'Passwords do not match.';
        }
      case 4:
        for (final question in widget.config.questions) {
          final key = 'answers.${question.key}';
          if (answers[question.key]!.text.trim().isEmpty) {
            errors[key] = 'Answer is required.';
          }
        }
    }
    return errors;
  }

  void _next() {
    final errors = _localErrors(_step);
    if (errors.isNotEmpty) {
      setState(() {
        _fieldErrors = {..._fieldErrors, ...errors};
        _error = 'Please check the highlighted fields.';
      });
      _scrollToTop();
      return;
    }
    setState(() {
      _error = null;
      if (_step < _stepCount - 1) _step += 1;
    });
    _scrollToTop();
  }

  void _back() {
    if (_step == 0) return;
    setState(() {
      _error = null;
      _step -= 1;
    });
    _scrollToTop();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final last = _step == _stepCount - 1;
    return ResponsiveAuthCard(
      maxWidth: 560,
      footer: _nav(last),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // The full masthead only on the first screen: repeating it on every
          // step pushes the fields below the fold on a small phone.
          if (_step == 0) ...[
            const FlowLogo(),
            const SizedBox(height: 20),
            const Eyebrow('Create account'),
            Text(
              'Join ${widget.config.systemName}',
              style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
            ),
            Text(
              'One account for all your barangay document requests.',
              style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted),
            ),
            const SizedBox(height: 18),
          ],
          SizedBox(key: _topKey),
          _progress(),
          const SizedBox(height: 16),
          Text(
            _stepTitles[_step],
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 3),
          Text(
            _stepBlurbs[_step],
            style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted),
          ),
          const SizedBox(height: 16),
          ..._stepBody(),
          // Honeypot: invisible to people, filled by bots (protection 9).
          Offstage(
            offstage: true,
            child: AuthField(
              controller: website,
              label: 'Website',
              hint: 'Leave blank',
            ),
          ),
          if (_error != null) ErrorBanner(message: _error!),
        ],
      ),
    );
  }

  Widget _progress() {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'STEP ${_step + 1} OF $_stepCount',
          style: TextStyle(
            fontSize: AppTokens.fsEyebrow,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            color: c.primary,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var i = 0; i < _stepCount; i++) ...[
              Expanded(
                child: Container(
                  height: 5,
                  decoration: BoxDecoration(
                    color: i <= _step ? c.primary : c.border,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              if (i < _stepCount - 1) const SizedBox(width: 4),
            ],
          ],
        ),
      ],
    );
  }

  List<Widget> _stepBody() {
    return switch (_step) {
      0 => _nameStep(),
      1 => _detailsStep(),
      2 => _addressStep(),
      3 => _accountStep(),
      4 => _questionsStep(),
      _ => _reviewStep(),
    };
  }

  List<Widget> _nameStep() {
    return [
      _residentNumberBlock(),
      AuthField(
        controller: firstName,
        label: 'First Name',
        hint: 'Juan',
        required: true,
        errorText: _err('first_name'),
      ),
      AuthField(
        controller: middleName,
        label: 'Middle Name',
        hint: 'Carlo',
        optional: true,
        errorText: _err('middle_name'),
      ),
      AuthField(
        controller: familyName,
        label: 'Family Name',
        hint: 'Dela Cruz',
        required: true,
        errorText: _err('family_name'),
      ),
      AuthDropdown(
        label: 'Name Extension',
        value: _nameExtension,
        options: ['None', ...widget.config.nameExtensionOptions],
        optional: true,
        onChanged: (value) => setState(() => _nameExtension = value),
        errorText: _err('name_extension'),
      ),
      AuthField(
        controller: birthdate,
        label: 'Birthdate',
        hint: 'Tap the calendar, or type YYYY-MM-DD',
        required: true,
        keyboardType: TextInputType.datetime,
        onChanged: _onBirthdateChanged,
        onTap: _pickBirthdate,
        suffix: IconButton(
          tooltip: 'Pick from a calendar',
          icon: const Icon(Icons.calendar_month_outlined),
          onPressed: _pickBirthdate,
        ),
        errorText: _err('birthdate'),
      ),
      if (age.text.isNotEmpty)
        _note('You are ${age.text} years old.')
      else
        _note('Your age is filled in for you once you pick a birthdate.'),
    ];
  }

  /// Residents do not carry an 8-digit barangay number (there is no such thing
  /// in the Philippines), so the app issues one instead of asking for it. The
  /// opt-in is for people who already registered at the hall and were given a
  /// number to type.
  Widget _residentNumberBlock() {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          decoration: BoxDecoration(
            color: c.surfaceSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: CheckboxListTile(
              value: _hasIdNumber,
              onChanged: (value) => setState(() => _hasIdNumber = value ?? false),
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'I already have a barangay number',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                _hasIdNumber
                    ? 'Type the number the barangay gave you.'
                    : 'Leave this unticked if you are new — the barangay will '
                        'issue your number when you register.',
                style: TextStyle(fontSize: 11, color: c.muted, height: 1.35),
              ),
            ),
          ),
        ),
        if (_hasIdNumber)
          AuthField(
            controller: idNumber,
            label: 'ID Number',
            hint: '2026-0042',
            required: true,
            keyboardType: TextInputType.number,
            errorText: _err('id_number'),
          )
        else
          _note(
            'Your number will look like 2026-0042. It is written on your '
            'barangay record, not on a government ID.',
          ),
      ],
    );
  }

  List<Widget> _detailsStep() {
    return [
      AuthDropdown(
        label: 'Civil Status',
        value: _civilStatus,
        options: widget.config.civilStatusOptions,
        required: true,
        onChanged: (value) => setState(() => _civilStatus = value),
        errorText: _err('civil_status'),
      ),
      AuthField(
        controller: governmentId,
        label: 'Government ID Number',
        hint: 'xx-xxxxxxxxx-x',
        required: true,
        errorText: _err('government_id'),
      ),
      _note('Stored encrypted. Only you can see it.'),
      AuthField(
        controller: yearsOfResidency,
        label: 'Years of Residency',
        hint: '0–99',
        required: true,
        keyboardType: TextInputType.number,
        errorText: _err('years_of_residency'),
      ),
      AuthField(
        controller: householdSize,
        label: 'Household Size',
        hint: '1–20',
        optional: true,
        keyboardType: TextInputType.number,
        errorText: _err('household_size'),
      ),
    ];
  }

  List<Widget> _addressStep() {
    return [
      _barangayPicker(),
      _placeBlock(),
      AuthField(
        controller: street,
        label: 'Purok / Street',
        hint: 'House number and street — e.g. 12 Mabini St',
        required: true,
        errorText: _err('street'),
      ),
      AuthDropdown(
        label: 'Purok / Zone',
        value: _purok,
        options: widget.config.purokOptions,
        required: true,
        onChanged: (value) => setState(() => _purok = value),
        errorText: _err('purok'),
      ),
      AuthField(
        controller: zipCode,
        label: 'ZIP Code',
        hint: '4 digits, e.g. 8600',
        required: true,
        keyboardType: TextInputType.number,
        maxLength: 4,
        errorText: _err('zip_code'),
      ),
    ];
  }

  List<Widget> _accountStep() {
    return [
      AuthField(
        controller: email,
        label: 'Email',
        hint: 'you@example.com',
        required: true,
        keyboardType: TextInputType.emailAddress,
        errorText: _err('email'),
        helperText: 'Your one-time codes are sent here.',
      ),
      AuthField(
        controller: contactNumber,
        label: 'Contact Number',
        hint: '09XXXXXXXXX',
        required: true,
        keyboardType: TextInputType.phone,
        errorText: _err('contact_number'),
      ),
      AuthField(
        controller: username,
        label: 'Username',
        hint:
            '${widget.config.minUsername}–${widget.config.maxUsername} letters or digits, starts with a letter',
        required: true,
        onChanged: _checkUsername,
        errorText: _err('username'),
        helperText: _usernameMessage,
      ),
      AuthField(
        controller: password,
        label: 'Password',
        hint: 'At least ${widget.config.minPassword} characters',
        required: true,
        obscure: _obscurePassword,
        suffix: IconButton(
          tooltip: _obscurePassword ? 'Show password' : 'Hide password',
          icon: Icon(
            _obscurePassword
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
          ),
          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
        ),
        errorText: _err('password'),
        onChanged: (_) => setState(() {}),
      ),
      PasswordStrengthMeter(
        password: password.text,
        minLength: widget.config.minPassword,
      ),
      AuthField(
        controller: reEnterPassword,
        label: 'Re-enter Password',
        hint: 'Type the same password',
        required: true,
        obscure: true,
        errorText: _err('re_enter_password'),
      ),
    ];
  }

  List<Widget> _questionsStep() {
    return [
      for (final question in widget.config.questions)
        AuthField(
          controller: answers[question.key]!,
          label: 'Q${question.key}. ${question.text}',
          hint: 'Your answer',
          required: true,
          errorText: _err('answers.${question.key}'),
        ),
      _note('Answers are hashed and are never shown back to you.'),
    ];
  }

  List<Widget> _reviewStep() {
    final extension = _nameExtension == 'None' ? '' : (_nameExtension ?? '');
    final name = [
      firstName.text,
      middleName.text,
      familyName.text,
      extension,
    ].map((part) => part.trim()).where((part) => part.isNotEmpty).join(' ');
    final birth = birthdate.text.trim();
    final address = [
      street.text,
      _barangayNameValue,
      municipality.text,
      province.text,
      zipCode.text,
    ].map((part) => part.trim()).where((part) => part.isNotEmpty).join(', ');
    final govId = governmentId.text.trim();
    final govDigits = govId.replaceAll(RegExp(r'[^0-9]'), '');
    return [
      _reviewSection('Your name', 0, [
        (
          'Barangay number',
          _hasIdNumber ? idNumber.text.trim() : 'Will be issued at registration',
        ),
        ('Name', name),
        (
          'Birthdate',
          birth.isEmpty
              ? ''
              : '$birth${age.text.isEmpty ? '' : ' · ${age.text} years old'}',
        ),
      ]),
      _reviewSection('Your details', 1, [
        ('Civil status', _civilStatus ?? ''),
        (
          'Government ID',
          govDigits.length >= 4
              ? '•••• ${govDigits.substring(govDigits.length - 4)}'
              : govId,
        ),
        ('Years of residency', yearsOfResidency.text.trim()),
        ('Household size', householdSize.text.trim()),
      ]),
      _reviewSection('Where you live', 2, [
        ('Address', address),
        ('Purok / Zone', _purok ?? ''),
      ]),
      _reviewSection('Contact and sign-in', 3, [
        ('Email', email.text.trim()),
        ('Contact number', contactNumber.text.trim()),
        ('Username', username.text.trim()),
        ('Password', password.text.isEmpty ? '' : 'Set'),
      ]),
      _reviewSection('Security questions', 4, [
        (
          'Answers',
          widget.config.questions.isEmpty
              ? ''
              : 'Q${widget.config.questions.map((q) => q.key).join(', Q')} — set',
        ),
      ]),
      const SizedBox(height: 2),
      _consentBox(),
    ];
  }

  Widget _note(String text) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 14, color: c.muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _reviewSection(String title, int step, List<(String, String)> rows) {
    final c = AppColors.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 12),
      decoration: BoxDecoration(
        color: c.surfaceSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: TextStyle(
                    fontSize: AppTokens.fsEyebrow,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                    color: c.muted,
                  ),
                ),
              ),
              TextButton(
                onPressed: _busy ? null : () => _goTo(step),
                style: TextButton.styleFrom(
                  minimumSize: const Size(
                    AppTokens.minTapTarget,
                    AppTokens.minTapTarget,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const Text('Edit'),
              ),
            ],
          ),
          for (final row in rows)
            Padding(
              padding: const EdgeInsets.only(top: 4, right: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 112,
                    child: Text(
                      row.$1,
                      style: TextStyle(
                        fontSize: AppTokens.fsSmall,
                        color: c.muted,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      row.$2.trim().isEmpty ? '—' : row.$2,
                      style: const TextStyle(
                        fontSize: AppTokens.fsSmall,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _consentBox() {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          decoration: BoxDecoration(
            color: c.surfaceSoft,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _consentError == null ? c.border : c.red,
            ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CheckboxListTile(
                  value: _consent,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                            _consent = value ?? false;
                            _consentError = null;
                          }),
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text(
                    'I have read the Privacy Notice and agree to the collection '
                    'and processing of my personal data in accordance with the '
                    'Data Privacy Act of 2012 (RA 10173).',
                    style: TextStyle(fontSize: 12, height: 1.4),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            PrivacyNoticeScreen(session: widget.session),
                      ),
                    ),
                    child: const Text('Read the Privacy Notice'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_consentError != null) ...[
          const SizedBox(height: 6),
          Text(
            _consentError!,
            style: TextStyle(fontSize: 11, color: c.red),
          ),
        ],
      ],
    );
  }

  Widget _nav(bool last) {
    final c = AppColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (_step > 0) ...[
              Expanded(
                flex: 2,
                child: FlowButton(
                  label: 'Back',
                  secondary: true,
                  full: true,
                  onTap: _busy ? null : _back,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 3,
              child: Opacity(
                opacity: _busy ? 0.55 : 1,
                child: FlowButton(
                  label: last ? 'Create account' : 'Next',
                  full: true,
                  trailingIcon: last ? null : Icons.arrow_forward,
                  onTap: _busy ? null : (last ? _submit : _next),
                ),
              ),
            ),
          ],
        ),
        if (_step == 0)
          Center(
            child: TextButton(
              onPressed: _busy ? null : widget.onSwitch,
              child: Text(
                'Already have an account? Sign in',
                style: TextStyle(
                  fontSize: AppTokens.fsSmall,
                  fontWeight: FontWeight.w700,
                  color: c.primary,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _barangayPicker() {
    final c = AppColors.of(context);
    if (_loadingBarangays) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: SizedBox(
            height: 18,
            width: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_openBarangays.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(
          _barangayError ??
              'No barangay is accepting registrations yet. Please check back '
                  'soon.',
          style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted),
        ),
      );
    }
    return AuthDropdown(
      label: 'Barangay',
      value: _barangayId == null
          ? null
          : _openBarangays
              .firstWhere((b) => b['id'] == _barangayId)['name'] as String,
      options: _openBarangays.map((b) => b['name'] as String).toList(),
      required: true,
      errorText: _err('barangay_name') ?? _barangayError,
      onChanged: (name) {
        for (final barangay in _openBarangays) {
          if (barangay['name'] == name) {
            _selectBarangay(barangay['id'] as int);
            return;
          }
        }
      },
    );
  }

  /// City, province and country come from the barangay record. One line of
  /// text replaces three inputs; Edit reveals them when the record is wrong.
  Widget _placeBlock() {
    final c = AppColors.of(context);
    final city = municipality.text.trim();
    final provinceName = province.text.trim();
    final countryName = country.text.trim();
    final needsFields = _showPlaceFields || city.isEmpty || provinceName.isEmpty;

    if (needsFields) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AuthField(
            controller: municipality,
            label: 'Municipality / City',
            hint: 'Cabadbaran City',
            required: true,
            onChanged: (_) => _placeEdited = true,
            errorText: _err('municipality'),
          ),
          AuthField(
            controller: province,
            label: 'Province',
            hint: 'Agusan Del Norte',
            required: true,
            onChanged: (_) => _placeEdited = true,
            errorText: _err('province'),
          ),
          AuthField(
            controller: country,
            label: 'Country',
            hint: 'Philippines',
            required: true,
            onChanged: (_) => _placeEdited = true,
            errorText: _err('country'),
          ),
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: c.surfaceSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          Icon(Icons.place_outlined, size: 18, color: c.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Filled from your barangay',
                  style: TextStyle(
                    fontSize: AppTokens.fsMeta,
                    fontWeight: FontWeight.w600,
                    color: c.muted,
                  ),
                ),
                Text(
                  [city, provinceName, countryName]
                      .where((part) => part.isNotEmpty)
                      .join(', '),
                  style: const TextStyle(
                    fontSize: AppTokens.fsBody,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => setState(() => _showPlaceFields = true),
            child: const Text('Edit'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Forgot Password → question → OTP → Change Password
// ---------------------------------------------------------------------------

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({
    super.key,
    required this.session,
    required this.config,
  });

  final AuthSession session;
  final SecureConfig config;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final username = TextEditingController();
  final answer = TextEditingController();
  final reEnterAnswer = TextEditingController();
  final otp = TextEditingController();
  final password = TextEditingController();
  final reEnterPassword = TextEditingController();

  int _step = 0;
  List<AuthQuestion> _questions = const [];
  int? _selectedQuestion;
  String? _captchaToken;
  String? _captchaError;
  OtpChallenge? _challenge;
  String? _resetToken;
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  Map<String, String> _fieldErrors = {};
  int _seconds = 0;
  int _lockRemaining = 0;
  Timer? _timer;
  Timer? _lockTimer;

  @override
  void dispose() {
    username.dispose();
    answer.dispose();
    reEnterAnswer.dispose();
    otp.dispose();
    password.dispose();
    reEnterPassword.dispose();
    _timer?.cancel();
    _lockTimer?.cancel();
    super.dispose();
  }

  String? _err(String field) => _fieldErrors[field];

  void _startCountdown(int seconds) {
    _timer?.cancel();
    setState(() => _seconds = seconds);
    if (seconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_seconds <= 1) {
        timer.cancel();
        setState(() => _seconds = 0);
      } else {
        setState(() => _seconds -= 1);
      }
    });
  }

  void _startLock(int seconds) {
    _lockTimer?.cancel();
    setState(() => _lockRemaining = seconds);
    if (seconds <= 0) return;
    _lockTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_lockRemaining <= 1) {
        timer.cancel();
        setState(() => _lockRemaining = 0);
      } else {
        setState(() => _lockRemaining -= 1);
      }
    });
  }

  void _handleApi(ApiException e) {
    if (e.status == 423) _startLock(e.retryAfter ?? 0);
    setState(() {
      _fieldErrors = Map<String, String>.from(e.errors);
      _error = e.errors.isEmpty ? e.message : 'Please fix the highlighted fields.';
    });
  }

  Future<void> _start() async {
    if (username.text.trim().isEmpty) {
      setState(() => _error = 'Enter your username.');
      return;
    }
    if (widget.config.recaptchaEnabled &&
        (_captchaToken == null || _captchaToken!.isEmpty)) {
      setState(() => _captchaError = 'Please complete the CAPTCHA.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _captchaError = null;
    });
    try {
      final questions = await widget.session.forgotStart(
        username.text.trim(),
        _captchaToken,
      );
      if (!mounted) return;
      setState(() {
        _questions = questions;
        _selectedQuestion = questions.isEmpty ? null : questions.first.key;
        _step = 1;
      });
    } on ApiException catch (e) {
      if (mounted) _handleApi(e);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitAnswer() async {
    if (_selectedQuestion == null) {
      setState(() => _error = 'Choose one of your questions.');
      return;
    }
    if (answer.text != reEnterAnswer.text) {
      setState(() => _error = 'Answers do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = {};
    });
    try {
      final challenge = await widget.session.forgotAnswer(
        username: username.text.trim(),
        questionKey: _selectedQuestion!,
        answer: answer.text,
        reEnterAnswer: reEnterAnswer.text,
      );
      if (!mounted) return;
      setState(() {
        _challenge = challenge;
        _step = 2;
      });
      _startCountdown(challenge.resendAfterSeconds);
    } on ApiException catch (e) {
      if (mounted) _handleApi(e);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not check the answer.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyOtp() async {
    if (_challenge == null) return;
    if (otp.text.trim().length != 6) {
      setState(() => _error = 'Enter the 6-digit code.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final grant = await widget.session.forgotVerifyOtp(
        _challenge!.challenge,
        otp.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _resetToken = grant.token;
        _step = 3;
      });
    } on ApiException catch (e) {
      if (mounted) _handleApi(e);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not verify the code.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    if (_challenge == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final next = await widget.session.resendOtp(_challenge!.challenge);
      if (!mounted) return;
      setState(() => _challenge = next);
      _startCountdown(next.resendAfterSeconds);
    } on ApiException catch (e) {
      if (mounted) _handleApi(e);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not resend the code.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _change() async {
    if (_resetToken == null) {
      setState(() => _error = 'This password reset is no longer valid.');
      return;
    }
    if (password.text != reEnterPassword.text) {
      setState(
        () => _fieldErrors = {'re_enter_password': 'Passwords do not match.'},
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = {};
    });
    try {
      await widget.session.changePassword(
        _resetToken!,
        password.text,
        reEnterPassword.text,
      );
      if (!mounted) return;
      setState(() => _step = 4);
    } on ApiException catch (e) {
      if (mounted) _handleApi(e);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not change the password.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Forgot Password')),
      body: SafeArea(
        child: ResponsiveAuthCard(
          maxWidth: 520,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Step ${_step + 1} of 4',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                  color: AppColors.of(context).muted,
                ),
              ),
              const SizedBox(height: 8),
              if (_error != null) ErrorBanner(message: _error!),
              ..._body(),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _body() {
    final c = AppColors.of(context);
    if (_step == 0) {
      return [
        Text(
          'Find your account',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Enter your username and complete the CAPTCHA.',
          style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted),
        ),
        const SizedBox(height: 18),
        AuthField(
          controller: username,
          label: 'Username',
          hint: 'yourusername',
          required: true,
          errorText: _err('username'),
        ),
        CaptchaSection(
          config: widget.config,
          baseUrl: widget.session.authed().baseUrl,
          onToken: (token) => setState(() {
            _captchaToken = token;
            _captchaError = null;
          }),
          errorText: _captchaError,
        ),
        Opacity(
          opacity: _busy || _lockRemaining > 0 ? 0.55 : 1,
          child: FlowButton(
            label: 'Continue',
            full: true,
            onTap: _busy || _lockRemaining > 0 ? null : _start,
          ),
        ),
      ];
    }
    if (_step == 1) {
      return [
        Text(
          'Choose the following question',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Only the three questions you registered are shown.',
          style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted),
        ),
        const SizedBox(height: 10),
        for (final question in _questions)
          RadioListTile<int>(
            value: question.key,
            // ignore: deprecated_member_use
            groupValue: _selectedQuestion,
            // ignore: deprecated_member_use
            onChanged: (value) => setState(() => _selectedQuestion = value),
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Q${question.key}. ${question.text}',
              style: const TextStyle(fontSize: 13, height: 1.35),
            ),
          ),
        const SizedBox(height: 8),
        AuthField(
          controller: answer,
          label: 'Your Answer',
          hint: 'Your answer',
          required: true,
          errorText: _err('answer'),
        ),
        AuthField(
          controller: reEnterAnswer,
          label: 'Re-enter Answer',
          hint: 'Type the same answer',
          required: true,
          errorText: _err('re_enter_answer'),
        ),
        Opacity(
          opacity: _busy || _lockRemaining > 0 ? 0.55 : 1,
          child: FlowButton(
            label: 'Continue',
            full: true,
            onTap: _busy || _lockRemaining > 0 ? null : _submitAnswer,
          ),
        ),
      ];
    }
    if (_step == 2) {
      return [
        Text(
          'Enter the reset code',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'We sent a 6-digit code to ${_challenge?.email ?? 'your email'}.',
          style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted),
        ),
        const SizedBox(height: 18),
        AuthField(
          controller: otp,
          label: '6-digit code',
          hint: '000000',
          required: true,
          keyboardType: TextInputType.number,
          maxLength: 6,
        ),
        Opacity(
          opacity: _busy || _lockRemaining > 0 ? 0.55 : 1,
          child: FlowButton(
            label: 'Verify',
            full: true,
            onTap: _busy || _lockRemaining > 0 ? null : _verifyOtp,
          ),
        ),
        Center(
          child: TextButton(
            onPressed: _busy || _seconds > 0 ? null : _resend,
            child: Text(
              _seconds > 0 ? 'Resend code in ${_seconds}s' : 'Resend code',
              style: TextStyle(
                fontSize: AppTokens.fsSmall,
                fontWeight: FontWeight.w700,
                color: c.primary,
              ),
            ),
          ),
        ),
      ];
    }
    if (_step == 3) {
      return [
        Text(
          'Change Password',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Text(
          'Choose a new password. The last three are not allowed.',
          style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted),
        ),
        const SizedBox(height: 18),
        AuthField(
          controller: password,
          label: 'Enter Password',
          hint: 'At least ${widget.config.minPassword} characters',
          required: true,
          obscure: _obscure,
          onChanged: (_) => setState(() {}),
          suffix: IconButton(
            tooltip: _obscure ? 'Show password' : 'Hide password',
            icon: Icon(
              _obscure
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
          errorText: _err('password'),
        ),
        PasswordStrengthMeter(
          password: password.text,
          minLength: widget.config.minPassword,
        ),
        AuthField(
          controller: reEnterPassword,
          label: 'Re-enter Password',
          hint: 'Type the same password',
          required: true,
          obscure: true,
          errorText: _err('re_enter_password'),
        ),
        Opacity(
          opacity: _busy ? 0.55 : 1,
          child: FlowButton(
            label: 'Change Password',
            full: true,
            onTap: _busy ? null : _change,
          ),
        ),
      ];
    }
    return [
      const SuccessBanner(message: 'Successfully Change Password.'),
      Text(
        'Sign in with your new password.',
        style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted),
      ),
      const SizedBox(height: 16),
      FlowButton(
        label: 'Back to sign in',
        full: true,
        onTap: () => Navigator.of(context).popUntil((route) => route.isFirst),
      ),
    ];
  }
}

// ---------------------------------------------------------------------------
// Privacy Notice
// ---------------------------------------------------------------------------

class PrivacyNoticeScreen extends StatefulWidget {
  const PrivacyNoticeScreen({super.key, required this.session});

  final AuthSession session;

  @override
  State<PrivacyNoticeScreen> createState() => _PrivacyNoticeScreenState();
}

class _PrivacyNoticeScreenState extends State<PrivacyNoticeScreen> {
  Map<String, dynamic>? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.session.fetchPrivacyNotice();
      if (!mounted) return;
      setState(() => _data = data);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not load the Privacy Notice.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final body = (_data?['body'] as String? ?? '')
        .split('\n\n')
        .where((paragraph) => paragraph.trim().isNotEmpty)
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(_data?['title'] as String? ?? 'Privacy Notice')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_error != null) ErrorBanner(message: _error!),
              if (_data == null && _error == null)
                const Center(child: CircularProgressIndicator()),
              for (final paragraph in body)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text(
                    paragraph,
                    style: TextStyle(
                      fontSize: AppTokens.fsBody,
                      height: 1.5,
                      color: c.inkSoft,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}


