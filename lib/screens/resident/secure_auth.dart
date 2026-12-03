// IT 107 secure resident auth: registration, two-step log-in, OTP, password
// recovery and the privacy notice. The legacy `auth_screens.dart` stays for
// the original product tests; this file is what `ResidentRoot` shows.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../api/contact_number.dart';
import '../../api/secure_auth.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_chrome.dart';
import '../../widgets/common.dart';
import '../../widgets/page_through.dart';
import '../../widgets/phone_shell.dart';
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
    final showingRegister = _showRegister;
    return AppChrome(
      systemName: config.systemName,
      child: PhoneShell(
        child: PageThrough(
          tag: showingRegister ? 'secure-register' : 'secure-login',
          child: showingRegister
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

  /// A message that belongs to no single field — a lockout or an unreachable
  /// server. A refused password is shown on the fields themselves.
  String? _error;

  String? _captchaToken;
  String? _captchaError;

  /// A refusal about the credentials, shown on the fields.
  ///
  /// A rejected sign-in deliberately does not say whether the username or the
  /// password was wrong (TRU-3), so this one message sits on the password box
  /// and both boxes turn red. It is cleared the moment either one is edited.
  String? _credentialError;

  /// Bumped on every refusal, so pressing Sign in twice shakes again even
  /// though the message itself did not change.
  int _errorSignal = 0;

  /// Bumped on every failed submit, to clear the CAPTCHA automatically.
  int _captchaReset = 0;

  int _lockRemaining = 0;
  Timer? _lockTimer;

  /// Failed attempts the server has recorded for this account in the current
  /// streak. Drives the "attempt 2 of 5" meter and the dots above the button.
  int _failedAttempts = 0;

  /// The streak length that trips the first lockout, from /api/secure/config.
  int get _maxAttempts => widget.config.maxLoginAttempts;

  @override
  void initState() {
    super.initState();
    username.addListener(_clearCredentialError);
    password.addListener(_clearCredentialError);
  }

  @override
  void dispose() {
    username.dispose();
    password.dispose();
    _lockTimer?.cancel();
    super.dispose();
  }

  /// A corrected value should stop looking wrong immediately.
  void _clearCredentialError() {
    if (_credentialError == null || !mounted) return;
    setState(() => _credentialError = null);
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
    // The live rules already flag an empty box; this only stops the request.
    if (username.text.trim().isEmpty || password.text.isEmpty) return;
    if (widget.config.recaptchaEnabled &&
        (_captchaToken == null || _captchaToken!.isEmpty)) {
      setState(() => _captchaError = 'Please complete the CAPTCHA.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _captchaError = null;
      _credentialError = null;
    });
    try {
      final challenge = await widget.session.startLogin(
        username.text.trim(),
        password.text,
        _captchaToken,
      );
      if (!mounted) return;
      // A clean password starts a new streak; the server has already zeroed
      // its counter at this point.
      setState(() => _failedAttempts = 0);
      // The challenge is spent, and the next sign-in needs a fresh tick.
      _resetCaptcha();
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
      // The failure that reaches the limit locks the account server-side and
      // answers 401 + retry_after. Starting the countdown here means the panel
      // appears on that attempt instead of only on the next one.
      final attempts = e.failedAttempts ?? _failedAttempts;
      final justLocked = e.retryAfter != null &&
          e.retryAfter! > 0 &&
          attempts >= _maxAttempts;
      final locked = e.status == 423 || justLocked;
      if (locked) _startLock(e.retryAfter ?? 0);
      setState(() {
        // The server owns the count; it survives a reload and a fresh browser,
        // which is the point of a server-side lockout.
        if (e.failedAttempts != null) _failedAttempts = e.failedAttempts!;
        if (locked) {
          // A lock is about the account, not one box, so it keeps a banner.
          _error = e.message;
          _credentialError = null;
        } else {
          // Either box may hold the wrong value and the server refuses to say
          // which (TRU-3), so both are marked red and one carries the message.
          _credentialError = e.message;
          _error = null;
          _errorSignal += 1;
        }
      });
      // The token was spent on this attempt and cannot be reused.
      _resetCaptcha();
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _error = 'Could not reach the server. Is the API running?',
      );
      _resetCaptcha();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Clears the CAPTCHA box after an attempt that used its token.
  void _resetCaptcha() {
    setState(() {
      _captchaToken = null;
      _captchaReset += 1;
    });
  }

  /// The live rule for a box: what it must contain before it is worth sending.
  String? _requiredRule(String? value, String label) =>
      (value ?? '').trim().isEmpty ? '$label is required.' : null;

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
            // Not an email: the field below is the password, and sign-in takes
            // the username the resident chose. The hint shows the shape the
            // server accepts (starts with a letter, letters and digits only).
            hint: 'juandelacruz',
            required: true,
            keyboardType: TextInputType.text,
            // The refusal names no box, so both turn red; only the password
            // carries the sentence, to avoid printing it twice.
            invalid: _credentialError != null,
            errorSignal: _errorSignal,
            validator: (value) => _requiredRule(value, 'Username'),
            autovalidateMode: AutovalidateMode.onUserInteraction,
          ),
          AuthField(
            controller: password,
            label: 'Password',
            hint: '***********',
            required: true,
            obscure: _obscure,
            suffix: IconButton(
              tooltip: _obscure ? 'Show password' : 'Hide password',
              icon: Icon(
                _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
            errorText: _credentialError,
            errorSignal: _errorSignal,
            validator: (value) => _requiredRule(value, 'Password'),
            autovalidateMode: AutovalidateMode.onUserInteraction,
            // Passed into the field rather than stacked as a sibling below it,
            // so it sits under the password box instead of starting a new
            // section. The field contributes no gap of its own, so this row's
            // 44px touch height is the only spacing: the label centres in it,
            // leaving the form's usual ~14px either side instead of the 33px
            // that two stacked paddings used to add.
            trailing: TextButton(
              onPressed: locked || _busy ? null : _openForgotPassword,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
                minimumSize: const Size(0, AppTokens.minTapTarget),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Forgot password?',
                style: TextStyle(
                  fontSize: AppTokens.fsSmall,
                  fontWeight: FontWeight.w700,
                  color: locked ? c.muted : c.primary,
                ),
              ),
            ),
          ),
          if (locked)
            _lockPanel(c)
          else if (_failedAttempts > 0)
            _attemptMeter(c),
          CaptchaSection(
            config: widget.config,
            baseUrl: widget.session.authed().baseUrl,
            resetSignal: _captchaReset,
            onToken: (token) => setState(() {
              _captchaToken = token;
              _captchaError = null;
            }),
            errorText: _captchaError,
          ),
          // Only the messages that cannot be pinned to a field get a banner;
          // a wrong password is shown on the boxes instead.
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
          const SizedBox(height: 10),
          Center(
            child: TextButton(
              onPressed: locked || _busy ? null : widget.onSwitch,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 0),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
              child: Text.rich(
                TextSpan(
                  text: 'No account yet? ',
                  style: TextStyle(
                    fontSize: AppTokens.fsSmall,
                    fontWeight: FontWeight.w400,
                    color: c.muted,
                  ),
                  children: [
                    TextSpan(
                      text: 'Create one',
                      style: TextStyle(
                        fontSize: AppTokens.fsSmall,
                        fontWeight: FontWeight.w700,
                        color: locked ? c.muted : c.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openForgotPassword() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ForgotPasswordScreen(
          session: widget.session,
          config: widget.config,
        ),
      ),
    );
  }

  /// The lockout counter: progress toward the *next* lock, with the rung and
  /// the remaining budget in words.
  ///
  /// At 3 failures the first lock has already been served, so clamping the
  /// display to the first threshold printed "Attempt 3 of 3 — 0 tries left"
  /// forever while the account was not locked. The meter now follows the whole
  /// ladder: "Attempt 5 of 6 — 1 try left" on the way to the second lock.
  Widget _attemptMeter(AppColors c) {
    final used = _failedAttempts;
    final nextLock = widget.config.nextLockAt(used);
    final rung = widget.config.tierFor(used);
    final pastLadder = nextLock == null;
    // Before the ladder is exhausted the fraction counts toward the next lock.
    // Past it every failure locks, so there is no "next" to count toward and
    // the display says so instead of inventing a target.
    final left = pastLadder ? 1 : (nextLock - used).clamp(1, nextLock);
    final danger = left <= 1;
    final accent = danger ? c.red : c.orange;
    // Pips cover one segment of the ladder (previous rung → next lock), so the
    // row is the same width wherever the account is. Past the last rung there
    // is no segment left to fill, so it shows a single full block.
    final segmentStart = rung?.failures ?? 0;
    final slots = pastLadder
        ? 1
        : (nextLock - segmentStart).clamp(1, 9);
    final filled = pastLadder
        ? 1
        : (used - segmentStart).clamp(0, slots);
    final served = rung == null ? '' : ' • ${rung.seconds}s lock';
    final nextSeconds = widget.config.nextLockSeconds(used);
    return Semantics(
      liveRegion: true,
      label: pastLadder
          ? 'Failed attempt $used. The longest lock repeats.'
          : 'Failed attempt $used of $nextLock$served',
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
        decoration: BoxDecoration(
          color: danger ? c.redSoft : c.orangeSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  danger ? Icons.gpp_maybe_outlined : Icons.info_outline,
                  size: 15,
                  color: accent,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    // "of N" is the NEXT lock, so it never reads "3 of 3" while
                    // the account is still open.
                    pastLadder
                        ? 'Attempt $used — longest lock repeats'
                        : 'Attempt $used of $nextLock',
                    style: TextStyle(
                      fontSize: AppTokens.fsSmall,
                      fontWeight: FontWeight.w800,
                      color: accent,
                    ),
                  ),
                ),
                Text(
                  // The label is the point: "2 tries left" is what someone
                  // actually needs to know, not the fraction.
                  left == 1 ? '1 try left' : '$left tries left',
                  style: TextStyle(
                    fontSize: AppTokens.fsEyebrow,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < slots; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Expanded(
                    child: Container(
                      height: 4,
                      decoration: BoxDecoration(
                        color: i < filled
                            ? accent
                            : accent.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (left == 1) ...[
              const SizedBox(height: 7),
              Text(
                // Names the lock that is about to happen, which past the first
                // rung is not the one already served.
                nextSeconds == null
                    ? 'One more failed attempt locks this account.'
                    : 'One more failed attempt locks this account for '
                        '$nextSeconds seconds.',
                style: TextStyle(
                  fontSize: AppTokens.fsEyebrow,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The active lockout: tier badge, live countdown, and the server rule.
  Widget _lockPanel(AppColors c) {
    return Semantics(
      liveRegion: true,
      label: 'Account locked. Try again in $_lockRemaining seconds.',
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: c.redSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(Icons.lock_clock, size: 15, color: c.red),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Account locked',
                    style: TextStyle(
                      fontSize: AppTokens.fsSmall,
                      fontWeight: FontWeight.w800,
                      color: c.red,
                    ),
                  ),
                ),
                Text(
                  '${_lockRemaining}s',
                  style: TextStyle(
                    fontSize: AppTokens.fsBody,
                    fontWeight: FontWeight.w800,
                    color: c.red,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Too many failed attempts. Sign in unlocks automatically when '
              'the timer reaches zero — or reset the password now.',
              style: TextStyle(
                fontSize: AppTokens.fsEyebrow,
                height: 1.4,
                color: c.red,
              ),
            ),
          ],
        ),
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

  /// A refusal of the code itself, shown under the box.
  String? _codeError;

  /// A problem that is not about the code — a resend that could not be sent.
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
    // The live rule already flags a short or empty code; this only stops the
    // request. The server still checks it.
    if (value.length != 6) return;
    setState(() {
      _busy = true;
      _codeError = null;
      _error = null;
    });
    try {
      await widget.verify(value);
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _codeError = e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _codeError = 'Could not verify the code. Try again.');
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
                errorText: _codeError,
                validator: (value) {
                  final text = (value ?? '').trim();
                  if (text.isEmpty) return 'Enter the 6-digit code.';
                  if (text.length != 6) return 'Enter the 6-digit code.';
                  return null;
                },
                autovalidateMode: AutovalidateMode.onUserInteraction,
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
  final firstName = TextEditingController();
  final middleName = TextEditingController();
  final familyName = TextEditingController();
  /// Free-typed suffix when "Other" is chosen; unused otherwise.
  final nameExtensionOther = TextEditingController();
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
  String? _governmentIdType;
  String? _purok;
  bool _consent = false;
  bool _busy = false;
  bool _obscurePassword = true;

  /// A failure that belongs to no field — an unreachable server, or a refusal
  /// the server could not pin to one. Field problems are shown on the fields.
  String? _error;
  String? _consentError;
  Map<String, String> _fieldErrors = {};
  String? _captchaToken;
  String? _captchaError;

  /// Bumped whenever a submit spends the CAPTCHA token, so the box clears
  /// itself instead of showing a tick the server will not accept again.
  int _captchaReset = 0;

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
      firstName,
      middleName,
      familyName,
      nameExtensionOther,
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

  /// A server rejection of `name_extension` belongs under the free-text box
  /// when the resident chose "Other" — putting it under the dropdown would
  /// point at a control they already answered.
  String? get _nameExtensionError =>
      _nameExtension == 'Other' ? _fieldErrors['name_extension'] : null;

  /// What the server should receive: "" when nothing was chosen, the
  /// free-typed suffix when "Other" was picked, otherwise the dropdown value.
  String get _nameExtensionValue {
    final choice = _nameExtension;
    if (choice == null || choice == 'None') return '';
    if (choice == 'Other') return nameExtensionOther.text.trim();
    return choice;
  }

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
    // Keep hyphens and apostrophes: "Bay-ang" is a real barangay name, and
    // splitting it into "Bay ang" fails the server's Title Case rule.
    final letters = value.replaceAll(RegExp(r"[^A-Za-z\-'. ]"), ' ');
    return letters.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Whole years between [birthdate] and [now], counting a birthday that has
  /// not happened yet this year as not reached.
  ///
  /// One copy on purpose: the derived Age box, the field's live rule and the
  /// Next check all have to agree, and three hand-copied versions of this
  /// arithmetic is how an 18th-birthday boundary starts disagreeing with
  /// itself.
  static int _yearsSince(DateTime birthdate, DateTime now) {
    var years = now.year - birthdate.year;
    if (now.month < birthdate.month ||
        (now.month == birthdate.month && now.day < birthdate.day)) {
      years -= 1;
    }
    return years;
  }

  void _onBirthdateChanged(String _) {
    final parsed = DateTime.tryParse(birthdate.text.trim());
    age.text = parsed == null ? '' : '${_yearsSince(parsed, DateTime.now())}';
    // The Age field and its hint live in the same step, so the step has to
    // rebuild for the derived value to appear as the date is typed.
    if (mounted) setState(() {});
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
      _captchaError = null;
    });
    if (!_consent) {
      setState(
        () => _consentError =
            'You must agree to the Privacy Notice to register.',
      );
      return;
    }
    // Protection 7 / rubric F6: registration carries its own CAPTCHA now, so
    // all three forms (register, log-in, Forgot) are covered, and a missing
    // token is refused before anything is sent.
    if (widget.config.recaptchaEnabled &&
        (_captchaToken == null || _captchaToken!.isEmpty)) {
      setState(() => _captchaError = 'Please complete the CAPTCHA.');
      return;
    }
    final normalizedContact = ContactNumber.normalize(contactNumber.text);

    final payload = <String, dynamic>{
      'first_name': firstName.text.trim(),
      'middle_name': middleName.text.trim(),
      'family_name': familyName.text.trim(),
      'name_extension': _nameExtensionValue,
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
      'government_id_type': _governmentIdType,
      'government_id': governmentId.text.trim(),
      'contact_number': normalizedContact,
      'household_size': householdSize.text.trim(),
      'answers': {
        for (final question in widget.config.questions)
          '${question.key}': answers[question.key]?.text.trim() ?? '',
      },
      'consent': _consent,
      'consent_version': widget.config.privacyVersion,
      'captcha_token': _captchaToken,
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
      final errors = Map<String, String>.from(e.errors);
      setState(() {
        _fieldErrors = errors;
        _consentError = errors['consent'];
        // With field-level errors the fields carry the message; the banner is
        // only for a refusal the server could not pin to a field.
        _error = errors.isEmpty ? e.message : null;
        // The token was spent on the attempt, so it can never be reused.
        _captchaToken = null;
        _captchaError = null;
        _captchaReset += 1;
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
      setState(() {
        _error = 'Could not reach the server. Is the API running?';
        _captchaToken = null;
        _captchaReset += 1;
      });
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
    'government_id_type',
    'government_id',
    'years_of_residency',
    'household_size',
  };

  int _step = 0;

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

  GovernmentIdType? get _govIdType =>
      widget.config.governmentIdType(_governmentIdType);

  /// Changing the ID kind changes the number's shape. A value that still fits
  /// the new shape (for example between two LGU-issued IDs) is kept; anything
  /// else is cleared, because leaving a rejected number in the box would look
  /// like the app lost the answer.
  void _selectGovernmentIdType(GovernmentIdType? type) {
    if (type == null) return;
    final current = governmentId.text.trim();
    setState(() {
      _governmentIdType = type.key;
      _fieldErrors.remove('government_id_type');
      if (current.isNotEmpty && !type.regExp.hasMatch(current)) {
        governmentId.clear();
        _fieldErrors.remove('government_id');
      }
    });
  }

  String get _barangayNameValue {
    for (final barangay in _openBarangays) {
      if (barangay['id'] == _barangayId) {
        return _cleanBarangayName(barangay['name'] as String? ?? '');
      }
    }
    return '';
  }

  /// The puroks belong to one barangay: La Union has 12, Bay-ang 8. The count
  /// travels with the directory entry, so changing the barangay changes the
  /// list. If the server did not send one, the seeded fallback still renders.
  List<String> get _purokOptions {
    for (final barangay in _openBarangays) {
      if (barangay['id'] == _barangayId) {
        final count = (barangay['purok_count'] as num?)?.toInt() ?? 0;
        if (count > 0) {
          return [for (var n = 1; n <= count; n++) 'Purok $n'];
        }
      }
    }
    return widget.config.purokOptions;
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
    final count = (match['purok_count'] as num?)?.toInt() ?? 0;
    final validPuroks = count > 0
        ? [for (var n = 1; n <= count; n++) 'Purok $n']
        : widget.config.purokOptions;
    setState(() {
      _barangayId = id;
      _applyPlace(match!);
      // Keeping "Purok 11" after switching to a barangay with five puroks
      // would submit a value the server rejects.
      if (_purok != null && !validPuroks.contains(_purok)) {
        _purok = null;
      }
      _fieldErrors.remove('barangay_name');
      _fieldErrors.remove('purok');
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

  /// The live rule for a name box: required when it must be, and the first
  /// letter of each word capitalised (handout rule 7). The server repeats both
  /// checks; this exists so the resident hears about it while typing.
  String? _nameRule(String? value, String label, {required bool required}) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return required ? '$label is required.' : null;
    if (text
        .split(' ')
        .any((word) => word.isNotEmpty && word[0] != word[0].toUpperCase())) {
      return 'First letter of your name must be capital.';
    }
    return null;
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

    /// Rule 7: the first letter of every word must already be capital. The
    /// server refuses a lowercase name with this message; checking it here
    /// too stops a resident walking five steps before hearing about it.
    void capitalised(String key, TextEditingController controller) {
      final value = controller.text.trim();
      if (value.isEmpty) return;
      if (value
          .split(' ')
          .any((word) => word.isNotEmpty && word[0] != word[0].toUpperCase())) {
        errors[key] = 'First letter of your name must be capital.';
      }
    }

    bool matches(TextEditingController controller, RegExp pattern) =>
        pattern.hasMatch(controller.text.trim());

    switch (step) {
      case 0:
        required('first_name', firstName, 'First Name');
        required('family_name', familyName, 'Family Name');
        capitalised('first_name', firstName);
        capitalised('middle_name', middleName);
        capitalised('family_name', familyName);
        // A typed suffix must satisfy the same shape the server enforces, so
        // the resident is not walked to the review step to be told about it.
        // (Length is capped by the field's maxLength; the server re-checks.)
        if (_nameExtension == 'Other') {
          final typed = nameExtensionOther.text.trim();
          if (typed.isNotEmpty &&
              !RegExp(r'^[A-Za-z. ]+$').hasMatch(typed)) {
            errors['name_extension'] =
                'Name Extension may contain letters, periods and spaces only.';
          }
        }
        final birth = birthdate.text.trim();
        if (birth.isEmpty) {
          errors['birthdate'] = 'Birthdate is required.';
        } else if (!matches(birthdate, RegExp(r'^\d{4}-\d{2}-\d{2}$')) ||
            DateTime.tryParse(birth) == null) {
          errors['birthdate'] = 'Birthdate must look like YYYY-MM-DD.';
        } else {
          // Same checks the field makes, so Next never advances past a red box.
          final parsed = DateTime.parse(birth);
          final now = DateTime.now();
          final years = _yearsSince(parsed, now);
          if (parsed.isAfter(DateTime(now.year, now.month, now.day))) {
            errors['birthdate'] = 'Birthdate cannot be in the future.';
          } else if (parsed.year < 1900) {
            errors['birthdate'] = 'Birthdate is implausibly old.';
          } else if (years < 18) {
            errors['birthdate'] =
                'You must be at least 18 years old to register.';
          }
        }
      case 1:
        if (_civilStatus == null) {
          errors['civil_status'] = 'Please select a valid civil status.';
        }
        final idType = _govIdType;
        if (idType == null) {
          errors['government_id_type'] =
              'Choose the kind of government ID you will enter.';
        } else {
          final id = governmentId.text.trim();
          if (id.isEmpty) {
            errors['government_id'] = '${idType.numberLabel} is required.';
          } else if (!idType.regExp.hasMatch(id)) {
            errors['government_id'] =
                '${idType.numberLabel} must look like ${idType.hint}.';
          }
        }
        required('years_of_residency', yearsOfResidency, 'Years of Residency');
        // The field's own validator rejects an out-of-range count. Next has to
        // agree with it, or the step advances while the box is still red.
        final residency = int.tryParse(yearsOfResidency.text.trim());
        if (yearsOfResidency.text.trim().isNotEmpty &&
            (residency == null || residency < 0 || residency > 99)) {
          errors['years_of_residency'] =
              'Years of residency must be a whole number from 0 to 99.';
        }
        final households = int.tryParse(householdSize.text.trim());
        if (householdSize.text.trim().isNotEmpty &&
            (households == null || households < 1 || households > 20)) {
          errors['household_size'] =
              'Household size must be a whole number from 1 to 20.';
        }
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
        // Same rule as the field's own validator, so Next cannot advance past
        // a password the checklist still marks as incomplete.
        final passwordProblem = PasswordRules.of(
          password.text,
          widget.config.minPassword,
        ).error;
        if (passwordProblem != null) errors['password'] = passwordProblem;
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
      // The fields themselves turn red and explain what to fix; a summary line
      // above them would only repeat that.
      setState(() => _fieldErrors = {..._fieldErrors, ...errors});
      _scrollToTop();
      return;
    }
    setState(() {
      _fieldErrors = {};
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
          // Each step rebuilds from scratch. Without a per-step key the fields
          // are matched by position, so a new step's field inherits the
          // previous step's "already typed here" state and immediately
          // validates itself — an untouched box turns red and shakes on its
          // own. The key discards that state; the controllers are external, so
          // no typed value is lost when moving between steps.
          KeyedSubtree(
            key: ValueKey('register-step-$_step'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: _stepBody(),
            ),
          ),
          // Honeypot: invisible to people, filled by bots (protection 9).
          Offstage(
            offstage: true,
            child: AuthField(
              controller: website,
              label: 'Website',
              hint: 'Leave blank',
            ),
          ),
          // No summary line for field problems — those fields carry their own
          // messages. Only a failure with no field of its own needs a banner.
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
      AuthField(
        controller: firstName,
        label: 'First Name',
        hint: 'Juan',
        required: true,
        textCapitalization: TextCapitalization.words,
        errorText: _err('first_name'),
        validator: (value) => _nameRule(value, 'First Name', required: true),
        autovalidateMode: AutovalidateMode.onUserInteraction,
      ),
      AuthField(
        controller: middleName,
        label: 'Middle Name',
        hint: 'Carlo',
        optional: true,
        textCapitalization: TextCapitalization.words,
        errorText: _err('middle_name'),
        validator: (value) => _nameRule(value, 'Middle Name', required: false),
        autovalidateMode: AutovalidateMode.onUserInteraction,
      ),
      AuthField(
        controller: familyName,
        label: 'Family Name',
        hint: 'Dela Cruz',
        required: true,
        textCapitalization: TextCapitalization.words,
        errorText: _err('family_name'),
        validator: (value) => _nameRule(value, 'Family Name', required: true),
        autovalidateMode: AutovalidateMode.onUserInteraction,
      ),
      AuthDropdown(
        label: 'Name Extension',
        value: _nameExtension,
        // Handout 4.6: Jr., Sr. and "Other". "Other" opens a free-text box;
        // the typed suffix is saved as-is and is never added to this list.
        options: ['None', ...widget.config.nameExtensionOptions, 'Other'],
        optional: true,
        onChanged: (value) => setState(() {
          _nameExtension = value;
          if (value != 'Other') nameExtensionOther.clear();
          _fieldErrors.remove('name_extension');
        }),
        // While "Other" is selected the message belongs under the text box
        // below, not under the dropdown the resident already answered.
        errorText: _nameExtension == 'Other' ? null : _err('name_extension'),
      ),
      if (_nameExtension == 'Other')
        AuthField(
          controller: nameExtensionOther,
          label: 'Enter Name Extension',
          hint: 'For example III, IV or IX',
          optional: true,
          maxLength: 10,
          textCapitalization: TextCapitalization.characters,
          errorText: _nameExtensionError,
          validator: (value) {
            final typed = (value ?? '').trim();
            if (typed.isNotEmpty && !RegExp(r'^[A-Za-z. ]+$').hasMatch(typed)) {
              return 'Name Extension may contain letters, periods and spaces only.';
            }
            return null;
          },
          autovalidateMode: AutovalidateMode.onUserInteraction,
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
        validator: (value) {
          final birth = (value ?? '').trim();
          if (birth.isEmpty) return 'Birthdate is required.';
          if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(birth)) {
            return 'Birthdate must look like YYYY-MM-DD.';
          }
          final parsed = DateTime.tryParse(birth);
          if (parsed == null) return 'Birthdate must look like YYYY-MM-DD.';
          // The calendar cannot offer these, but typing can produce them, and
          // without this the box looked fine until the server answered. The
          // wording is the server's own (validate_birthdate).
          final today = DateTime.now();
          if (parsed.isAfter(DateTime(today.year, today.month, today.day))) {
            return 'Birthdate cannot be in the future.';
          }
          if (parsed.year < 1900) return 'Birthdate is implausibly old.';
          var years = today.year - parsed.year;
          if (today.month < parsed.month ||
              (today.month == parsed.month && today.day < parsed.day)) {
            years -= 1;
          }
          if (years < 18) {
            return 'You must be at least 18 years old to register.';
          }
          return null;
        },
        autovalidateMode: AutovalidateMode.onUserInteraction,
      ),
      // Handout page 10: Age is calculated from Birthdate and is read-only.
      // Never sent to the server — the backend recalculates it from the date
      // itself, because a browser value can be edited.
      AuthField(
        controller: age,
        label: 'Age',
        hint: 'Filled in from your birthdate',
        required: true,
        readOnly: true,
      ),
      if (age.text.isEmpty)
        _note('Your age is filled in for you once you pick a birthdate.'),
    ];
  }

  List<Widget> _detailsStep() {
    final idType = _govIdType;
    return [
      AuthDropdown(
        label: 'Civil Status',
        value: _civilStatus,
        options: widget.config.civilStatusOptions,
        required: true,
        onChanged: (value) => setState(() => _civilStatus = value),
        errorText: _err('civil_status'),
        validator: (value) => (value == null || value.isEmpty)
            ? 'Please select a valid civil status.'
            : null,
        autovalidateMode: AutovalidateMode.onUserInteraction,
      ),
      // The kind comes first: it decides what the number looks like, and a
      // resident holding only a senior citizen ID should not be shown a
      // 16-digit pattern that rejects their card.
      AuthDropdown(
        label: 'Government ID Type',
        hint: 'Select the ID you will show',
        value: idType?.label,
        options: [
          for (final type in widget.config.governmentIdTypes) type.label,
        ],
        required: true,
        onChanged: (label) {
          for (final type in widget.config.governmentIdTypes) {
            if (type.label == label) {
              _selectGovernmentIdType(type);
              return;
            }
          }
        },
        errorText: _err('government_id_type'),
        validator: (value) => (value == null || value.isEmpty)
            ? 'Choose the kind of government ID you will enter.'
            : null,
        autovalidateMode: AutovalidateMode.onUserInteraction,
      ),
      if (idType != null)
        AuthField(
          controller: governmentId,
          label: idType.numberLabel,
          hint: idType.hint,
          required: true,
          helperText: idType.note,
          keyboardType:
              idType.isNumeric ? TextInputType.number : TextInputType.text,
          inputFormatters: idType.isNumeric
              ? [
                  FilteringTextInputFormatter.digitsOnly,
                  GroupedIdFormatter(idType.groups),
                ]
              : [
                  FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9\- ]')),
                  if (idType.uppercase) const UpperCaseTextFormatter(),
                  LengthLimitingTextInputFormatter(30),
                ],
          errorText: _err('government_id'),
          validator: (value) {
            final id = (value ?? '').trim();
            if (id.isEmpty) return '${idType.numberLabel} is required.';
            if (!idType.regExp.hasMatch(id)) {
              return '${idType.numberLabel} must look like ${idType.hint}.';
            }
            return null;
          },
          autovalidateMode: AutovalidateMode.onUserInteraction,
        )
      else
        _note('Pick the kind of ID first — the number format follows it.'),
      _note('Stored encrypted. Only you can see it.'),
      AuthField(
        controller: yearsOfResidency,
        label: 'Years of Residency',
        hint: '0–99',
        required: true,
        keyboardType: TextInputType.number,
        errorText: _err('years_of_residency'),
        // Same shape as Household Size below it: required, and a value that is
        // present must be a whole number in range. Both messages are the
        // server's own (validate_years_of_residency / validate_household_size).
        validator: (value) {
          final typed = (value ?? '').trim();
          if (typed.isEmpty) return 'Years of Residency is required.';
          final years = int.tryParse(typed);
          if (years == null || years < 0 || years > 99) {
            return 'Years of residency must be a whole number from 0 to 99.';
          }
          return null;
        },
        autovalidateMode: AutovalidateMode.onUserInteraction,
      ),
      AuthField(
        controller: householdSize,
        label: 'Household Size',
        hint: '1–20',
        optional: true,
        keyboardType: TextInputType.number,
        errorText: _err('household_size'),
        validator: (value) {
          final typed = (value ?? '').trim();
          // Optional, but a value that is present must be a count. The wording
          // is the server's own (validate_household_size), so the same problem
          // reads identically whether the client or the server caught it.
          if (typed.isEmpty) return null;
          final size = int.tryParse(typed);
          if (size == null || size < 1 || size > 20) {
            return 'Household size must be a whole number from 1 to 20.';
          }
          return null;
        },
        autovalidateMode: AutovalidateMode.onUserInteraction,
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
        validator: (value) => (value ?? '').trim().isEmpty
            ? 'Purok / Street is required.'
            : null,
        autovalidateMode: AutovalidateMode.onUserInteraction,
      ),
      AuthDropdown(
        label: 'Purok / Zone',
        value: _purok,
        options: _purokOptions,
        required: true,
        onChanged: (value) => setState(() => _purok = value),
        errorText: _err('purok'),
        validator: (value) =>
            (value == null || value.isEmpty) ? 'Purok / Zone is required.' : null,
        autovalidateMode: AutovalidateMode.onUserInteraction,
      ),
      AuthField(
        controller: zipCode,
        label: 'ZIP Code',
        hint: '4 digits, e.g. 8600',
        required: true,
        keyboardType: TextInputType.number,
        maxLength: 4,
        errorText: _err('zip_code'),
        validator: (value) {
          final zip = (value ?? '').trim();
          if (zip.isEmpty) return 'ZIP Code is required.';
          if (!RegExp(r'^\d{4}$').hasMatch(zip)) {
            return 'ZIP Code must be exactly 4 digits.';
          }
          return null;
        },
        autovalidateMode: AutovalidateMode.onUserInteraction,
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
        validator: (value) {
          final mail = (value ?? '').trim();
          if (mail.isEmpty) return 'Email is required.';
          if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(mail)) {
            return 'Please enter a valid email address.';
          }
          return null;
        },
        autovalidateMode: AutovalidateMode.onUserInteraction,
      ),
      AuthField(
        controller: contactNumber,
        label: 'Contact Number',
        hint: '09XXXXXXXXX',
        required: true,
        keyboardType: TextInputType.phone,
        errorText: _err('contact_number'),
        validator: (value) {
          final typed = (value ?? '').trim();
          if (typed.isEmpty) return 'Contact number is required.';
          final normalized = ContactNumber.normalize(typed);
          if (normalized == null || normalized.isEmpty) {
            return 'Contact number must be 11 digits and start with 09.';
          }
          return null;
        },
        autovalidateMode: AutovalidateMode.onUserInteraction,
      ),
      AuthField(
        controller: username,
        label: 'Username',
        // An example, matching the sign-in screen, so the same field reads the
        // same way in both places. The length and letter rules are enforced
        // live by the validator below and named in its message.
        hint: 'juandelacruz',
        required: true,
        onChanged: _checkUsername,
        errorText: _err('username'),
        helperText: _usernameMessage,
        validator: (value) {
          final name = (value ?? '').trim();
          if (name.isEmpty) return 'Username is required.';
          if (name.length < widget.config.minUsername) {
            return 'Username must be at least ${widget.config.minUsername} characters.';
          }
          return null;
        },
        autovalidateMode: AutovalidateMode.onUserInteraction,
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
        validator: (value) => PasswordRules.of(
          value ?? '',
          widget.config.minPassword,
        ).error,
        autovalidateMode: AutovalidateMode.onUserInteraction,
      ),
      PasswordRequirementList(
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
        validator: (value) {
          final typed = value ?? '';
          if (typed.isEmpty) return 'Re-enter Password is required.';
          if (typed != password.text) return 'Passwords do not match.';
          return null;
        },
        autovalidateMode: AutovalidateMode.onUserInteraction,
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
          validator: (value) =>
              (value ?? '').trim().isEmpty ? 'Answer is required.' : null,
          autovalidateMode: AutovalidateMode.onUserInteraction,
        ),
      _note('Answers are hashed and are never shown back to you.'),
    ];
  }

  List<Widget> _reviewStep() {
    final extension = _nameExtensionValue;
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
          _govIdType == null
              ? govId
              : [
                  _govIdType!.label,
                  if (govDigits.length >= 4)
                    '•••• ${govDigits.substring(govDigits.length - 4)}'
                  else if (govId.isNotEmpty)
                    govId,
                ].join(' · '),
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
      CaptchaSection(
        config: widget.config,
        baseUrl: widget.session.authed().baseUrl,
        resetSignal: _captchaReset,
        onToken: (token) => setState(() {
          _captchaToken = token;
          _captchaError = null;
        }),
        errorText: _captchaError,
      ),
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
                  key: const ValueKey('consent-checkbox'),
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
      validator: (value) =>
          (value == null || value.isEmpty) ? 'Select your barangay.' : null,
      autovalidateMode: AutovalidateMode.onUserInteraction,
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
            validator: (value) => (value ?? '').trim().isEmpty
                ? 'Municipality / City is required.'
                : null,
            autovalidateMode: AutovalidateMode.onUserInteraction,
          ),
          AuthField(
            controller: province,
            label: 'Province',
            hint: 'Agusan Del Norte',
            required: true,
            onChanged: (_) => _placeEdited = true,
            errorText: _err('province'),
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Province is required.' : null,
            autovalidateMode: AutovalidateMode.onUserInteraction,
          ),
          AuthField(
            controller: country,
            label: 'Country',
            hint: 'Philippines',
            required: true,
            onChanged: (_) => _placeEdited = true,
            errorText: _err('country'),
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Country is required.' : null,
            autovalidateMode: AutovalidateMode.onUserInteraction,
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

  /// Bumped whenever a submit spends the CAPTCHA token, so the box clears
  /// itself instead of showing a tick the server will not accept again.
  int _captchaReset = 0;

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
      // Field-level refusals are shown by the fields; a banner would repeat
      // them. Anything the server could not pin to a field keeps the banner.
      _error = e.errors.isEmpty ? e.message : null;
      // Whatever the answer, the token was spent and cannot be reused.
      _captchaToken = null;
      _captchaError = null;
      _captchaReset += 1;
    });
  }

  Future<void> _start() async {
    // The username's live rule already flags an empty box.
    if (username.text.trim().isEmpty) return;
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
        _captchaToken = null;
        _captchaReset += 1;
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
    // Both live rules already flag a blank or mismatched pair.
    if (_selectedQuestion == null) {
      setState(() => _error = 'Choose one of your questions.');
      return;
    }
    if (answer.text != reEnterAnswer.text) return;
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
    // The code's live rule already flags a short value.
    if (otp.text.trim().length != 6) return;
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = {};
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
    // The confirmation box's live rule already says the two do not match.
    if (password.text != reEnterPassword.text) return;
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
              // Same reason as the registration wizard: without a per-step key
              // the fields are matched by position, so step 3's password box
              // inherits step 2's OTP box "already typed here" state and turns
              // red the moment the step appears.
              KeyedSubtree(
                key: ValueKey('forgot-step-$_step'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: _body(),
                ),
              ),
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
          hint: 'juandelacruz',
          required: true,
          errorText: _err('username'),
          validator: (value) => (value ?? '').trim().isEmpty
              ? 'Username is required.'
              : null,
          autovalidateMode: AutovalidateMode.onUserInteraction,
        ),
        CaptchaSection(
          config: widget.config,
          baseUrl: widget.session.authed().baseUrl,
          resetSignal: _captchaReset,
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
        // The wide layout puts this form inside a decorated Container, and a
        // ListTile paints its ripple on the nearest Material ancestor. Without
        // this the framework asserts ("ink splashes may be invisible") on every
        // build of this step, and the tap ripple lands on the card instead of
        // the row. A transparent Material scopes it to the list.
        Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final question in _questions)
                RadioListTile<int>(
                  value: question.key,
                  // ignore: deprecated_member_use
                  groupValue: _selectedQuestion,
                  // ignore: deprecated_member_use
                  onChanged: (value) =>
                      setState(() => _selectedQuestion = value),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    'Q${question.key}. ${question.text}',
                    style: const TextStyle(fontSize: 13, height: 1.35),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        AuthField(
          controller: answer,
          label: 'Your Answer',
          hint: 'Your answer',
          required: true,
          errorText: _err('answer'),
          validator: (value) =>
              (value ?? '').trim().isEmpty ? 'Answer is required.' : null,
          autovalidateMode: AutovalidateMode.onUserInteraction,
        ),
        AuthField(
          controller: reEnterAnswer,
          label: 'Re-enter Answer',
          hint: 'Type the same answer',
          required: true,
          errorText: _err('re_enter_answer'),
          // Handout page 17 words the recovery mismatch "Mismatch Password";
          // the confirmation box says what is actually wrong.
          validator: (value) {
            final typed = value ?? '';
            if (typed.isEmpty) return 'Re-enter Answer is required.';
            if (typed != answer.text) return 'Answers do not match.';
            return null;
          },
          autovalidateMode: AutovalidateMode.onUserInteraction,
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
          errorText: _err('otp') ?? _err('code'),
          validator: (value) {
            final typed = (value ?? '').trim();
            if (typed.length != 6) return 'Enter the 6-digit code.';
            return null;
          },
          autovalidateMode: AutovalidateMode.onUserInteraction,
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
          validator: (value) => PasswordRules.of(
            value ?? '',
            widget.config.minPassword,
          ).error,
          autovalidateMode: AutovalidateMode.onUserInteraction,
        ),
        PasswordRequirementList(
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
          // Handout page 17 gives Change Password its own wording.
          validator: (value) {
            final typed = value ?? '';
            if (typed.isEmpty) return 'Re-enter Password is required.';
            if (typed != password.text) return 'Mismatch Password';
            return null;
          },
          autovalidateMode: AutovalidateMode.onUserInteraction,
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


