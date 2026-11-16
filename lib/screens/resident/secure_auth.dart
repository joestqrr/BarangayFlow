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
  });

  final AuthSession session;
  final OtpChallenge challenge;
  final String title;
  final String subtitle;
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
  final barangayName = TextEditingController();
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
      barangayName,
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
        if (_barangayId != null && barangayName.text.trim().isEmpty) {
          barangayName.text = _cleanBarangayName(open.first['name'] as String);
        }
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

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _consentError = null;
      _fieldErrors = {};
    });
    if (_barangayId == null) {
      setState(() => _barangayError = 'Select your barangay.');
      return;
    }
    if (!_consent) {
      setState(
        () => _consentError =
            'You must agree to the Privacy Notice to register.',
      );
      return;
    }
    final normalizedContact = ContactNumber.normalize(contactNumber.text);
    if (normalizedContact == null || normalizedContact.isEmpty) {
      setState(() {
        _fieldErrors = {
          'contact_number': 'Contact number must be 11 digits and start with 09.',
        };
      });
      return;
    }
    if (password.text != reEnterPassword.text) {
      setState(() {
        _fieldErrors = {'re_enter_password': 'Passwords do not match.'};
      });
      return;
    }

    final payload = <String, dynamic>{
      'id_number': idNumber.text.trim(),
      'first_name': firstName.text.trim(),
      'middle_name': middleName.text.trim(),
      'family_name': familyName.text.trim(),
      'name_extension': _nameExtension == 'None' ? '' : (_nameExtension ?? ''),
      'birthdate': birthdate.text.trim(),
      'street': street.text.trim(),
      'barangay_name': barangayName.text.trim(),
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
          ),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _fieldErrors = Map<String, String>.from(e.errors);
        _consentError = e.errors['consent'];
        _error = e.errors.isEmpty ? e.message : 'Please fix the highlighted fields.';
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
    return ResponsiveAuthCard(
      maxWidth: 560,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const FlowLogo(),
          const SizedBox(height: 20),
          const Eyebrow('Create account'),
          Text(
            'Join ${widget.config.systemName}',
            style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800),
          ),
          Text(
            'One account for all your barangay document requests.',
            style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted),
          ),
          const SizedBox(height: 18),
          if (_barangayError != null) ErrorBanner(message: _barangayError!),
          _section('Barangay'),
          _barangayPicker(),
          _section('Personal information'),
          AuthField(
            controller: idNumber,
            label: 'ID Number',
            hint: 'xxxx-xxxx',
            required: true,
            keyboardType: TextInputType.number,
            errorText: _err('id_number'),
          ),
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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AuthField(
                  controller: birthdate,
                  label: 'Birthdate',
                  hint: 'YYYY-MM-DD',
                  required: true,
                  keyboardType: TextInputType.datetime,
                  onChanged: _onBirthdateChanged,
                  errorText: _err('birthdate'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AuthField(
                  controller: age,
                  label: 'Age',
                  hint: '—',
                  readOnly: true,
                ),
              ),
            ],
          ),
          _section('Address'),
          AuthField(
            controller: street,
            label: 'Purok / Street',
            hint: '12 Mabini St',
            required: true,
            errorText: _err('street'),
          ),
          AuthField(
            controller: barangayName,
            label: 'Barangay',
            hint: 'Poblacion',
            required: true,
            errorText: _err('barangay_name'),
          ),
          AuthField(
            controller: municipality,
            label: 'Municipality / City',
            hint: 'Cabadbaran City',
            required: true,
            errorText: _err('municipality'),
          ),
          AuthField(
            controller: province,
            label: 'Province',
            hint: 'Agusan Del Norte',
            required: true,
            errorText: _err('province'),
          ),
          AuthField(
            controller: country,
            label: 'Country',
            hint: 'Philippines',
            required: true,
            errorText: _err('country'),
          ),
          AuthField(
            controller: zipCode,
            label: 'ZIP Code',
            hint: '8600',
            required: true,
            keyboardType: TextInputType.number,
            errorText: _err('zip_code'),
          ),
          _section('Account'),
          AuthField(
            controller: email,
            label: 'Email',
            hint: 'you@example.com',
            required: true,
            keyboardType: TextInputType.emailAddress,
            errorText: _err('email'),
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
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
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
          _section('Barangay details'),
          AuthDropdown(
            label: 'Civil Status',
            value: _civilStatus,
            options: widget.config.civilStatusOptions,
            required: true,
            onChanged: (value) => setState(() => _civilStatus = value),
            errorText: _err('civil_status'),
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
            controller: yearsOfResidency,
            label: 'Years of Residency',
            hint: '0–99',
            required: true,
            keyboardType: TextInputType.number,
            errorText: _err('years_of_residency'),
          ),
          AuthField(
            controller: governmentId,
            label: 'Government ID Number',
            hint: 'xx-xxxxxxxxx-x',
            required: true,
            errorText: _err('government_id'),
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
            controller: householdSize,
            label: 'Household Size',
            hint: '1–20',
            optional: true,
            keyboardType: TextInputType.number,
            errorText: _err('household_size'),
          ),
          _section('Security questions'),
          Text(
            'Choose answers you will remember. Answers are hashed and are not '
            'shown back to you.',
            style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted),
          ),
          const SizedBox(height: 12),
          for (final question in widget.config.questions)
            AuthField(
              controller: answers[question.key]!,
              label: 'Q${question.key}. ${question.text}',
              hint: 'Your answer',
              required: true,
              errorText: _err('answers.${question.key}'),
            ),
          _section('Privacy consent'),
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
                    onChanged: (value) => setState(() {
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
          const SizedBox(height: 12),
          Offstage(
            offstage: true,
            child: AuthField(
              controller: website,
              label: 'Website',
              hint: 'Leave blank',
            ),
          ),
          if (_error != null) ErrorBanner(message: _error!),
          Opacity(
            opacity: _busy ? 0.55 : 1,
            child: FlowButton(
              label: 'Create account',
              full: true,
              onTap: _busy ? null : _submit,
            ),
          ),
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
      ),
    );
  }

  Widget _section(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 10),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.1,
          color: AppColors.of(context).muted,
        ),
      ),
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
          'No barangay is accepting registrations yet. Please check back soon.',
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
      onChanged: (name) {
        final match = _openBarangays.firstWhere((b) => b['name'] == name);
        setState(() {
          _barangayId = match['id'] as int;
          barangayName.text = _cleanBarangayName(name ?? '');
        });
      },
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


