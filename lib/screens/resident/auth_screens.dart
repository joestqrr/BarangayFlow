// Welcome + Login and Registration, drawn in the prototype's style.
// Login stays network-free until the user taps a button. The registration
// screen loads the public barangay directory once when it opens (Phase A:
// a resident must pick the barangay they are joining).
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../api/contact_number.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/page_through.dart';
import '../../widgets/phone_shell.dart';
import '../../widgets/server_address.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.session});
  final AuthSession session;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool showRegister = false;

  @override
  Widget build(BuildContext context) {
    // Fade-through on the login <-> register swap — the same main-page
    // motion the resident shell uses between tabs (one child mounted at a
    // time; never an AnimatedSwitcher crossfade).
    return PhoneShell(
      child: PageThrough(
        tag: showRegister ? 'register' : 'login',
        child: showRegister
            ? RegisterScreen(
                session: widget.session,
                onSwitch: () => setState(() => showRegister = false),
              )
            : LoginScreen(
                session: widget.session,
                onSwitch: () => setState(() => showRegister = true),
              ),
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.session, required this.onSwitch});
  final AuthSession session;
  final VoidCallback onSwitch;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool busy = false;
  String? error;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.session.signIn(email.text.trim(), password.text);
    } on ApiException catch (e) {
      setState(() => error = e.message);
    } catch (_) {
      setState(() => error = 'Could not reach the server. Is the API running?');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    // Section stagger mirrors the resident home's entrance (SoftRise 60ms
    // steps), so the splash handoff lands on a choreographed page instead
    // of a flat block. The error box plays its rise whenever it mounts.
    return ResponsiveAuthCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SoftRise(child: const FlowLogo()),
          const SizedBox(height: 24),
          SoftRise(
            delay: 60.ms,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Eyebrow('Welcome back'),
                Text('Sign in', style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
                Text('Track your barangay requests with ease.',
                    style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted)),
              ],
            ),
          ),
          const SizedBox(height: 24),
          SoftRise(delay: 100.ms, child: _fieldPair('Email', _emailInput())),
          const SizedBox(height: 17),
          SoftRise(delay: 140.ms, child: _fieldPair('Password', _passwordInput())),
          if (error != null) ...[
            const SizedBox(height: 12),
            SoftRise(child: _ErrorBox(message: error!)),
          ],
          const SizedBox(height: 20),
          SoftRise(delay: 180.ms, child: _actions()),
        ],
      ),
    );
  }

  Widget _actions() {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        busy
            ? const Center(child: CircularProgressIndicator())
            : FlowButton(label: 'Sign in', full: true, onTap: _signIn),
        const SizedBox(height: 8),
        Center(
          child: TextButton(
            onPressed: widget.onSwitch,
            child: Text("No account yet? Create one",
                style: TextStyle(
                    fontSize: AppTokens.fsSmall,
                    fontWeight: FontWeight.w700,
                    color: c.primary)),
          ),
        ),
        const ServerAddressLink(),
      ],
    );
  }

  /// Label above a single input — the login form's field unit.
  Widget _fieldPair(String label, Widget input) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: AppTokens.fsSmall,
                fontWeight: FontWeight.w700,
                color: AppColors.of(context).inkSoft)),
        const SizedBox(height: 7),
        input,
      ],
    );
  }

  Widget _emailInput() {
    return TextField(
      controller: email,
      keyboardType: TextInputType.emailAddress,
      decoration: const InputDecoration(hintText: 'you@example.com'),
    );
  }

  Widget _passwordInput() {
    return TextField(
      controller: password,
      obscureText: true,
      decoration: const InputDecoration(hintText: 'Your password'),
      onSubmitted: (_) => _signIn(),
    );
  }
}

/// Inline auth error banner — occupies flow (no overlay, no padding) and
/// fades+rises whenever it appears.
class _ErrorBox extends StatelessWidget {
  const _ErrorBox({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.redSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: c.red, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message,
                style: TextStyle(fontSize: AppTokens.fsSmall, color: c.red)),
          ),
        ],
      ),
    );
  }
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen(
      {super.key, required this.session, required this.onSwitch});
  final AuthSession session;
  final VoidCallback onSwitch;

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final email = TextEditingController();
  final password = TextEditingController();
  final fullName = TextEditingController();
  final address = TextEditingController();
  final contact = TextEditingController();
  final purok = TextEditingController();
  final birthdate = TextEditingController();
  bool busy = false;
  String? error;
  bool consent = false;

  /// Shown under the contact field itself: the value is optional, so the
  /// problem is local to one field and does not belong in the form banner.
  String? contactError;

  /// Phase D (plan §9): the exact consent text a resident agreed to is stamped
  /// on the account, so a later privacy-notice change is auditable.
  static const privacyConsentVersion = 'privacy-2026-01';

  // Public barangay directory (Phase A). Only barangays that accept
  // registrations are selectable; the rest are listed as unavailable.
  List<Map<String, dynamic>> _openBarangays = const [];
  int _closedCount = 0;
  int? _barangayId;
  bool loadingBarangays = true;
  String? barangayError;

  @override
  void initState() {
    super.initState();
    _loadBarangays();
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    fullName.dispose();
    address.dispose();
    contact.dispose();
    purok.dispose();
    birthdate.dispose();
    super.dispose();
  }

  Future<void> _loadBarangays() async {
    setState(() {
      loadingBarangays = true;
      barangayError = null;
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
        ..sort((a, b) =>
            (a['name'] as String).compareTo(b['name'] as String));
      if (!mounted) return;
      setState(() {
        _openBarangays = open;
        _closedCount = rows.length - open.length;
        _barangayId = open.isEmpty ? null : open.first['id'] as int;
        loadingBarangays = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        barangayError = e.message;
        loadingBarangays = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        barangayError = 'Could not load the barangay list.';
        loadingBarangays = false;
      });
    }
  }

  Future<void> _register() async {
    final barangayId = _barangayId;
    if (barangayId == null) {
      setState(() => error = 'Select your barangay.');
      return;
    }
    if (!consent) {
      setState(() => error = 'Please agree to the privacy notice.');
      return;
    }
    // Sending an unusable number means the office cannot text the resident
    // when the document is ready, so catch it here instead of storing it.
    final contactNumber = ContactNumber.normalize(contact.text);
    if (contactNumber == null) {
      setState(() => contactError = ContactNumber.error);
      return;
    }
    setState(() {
      busy = true;
      error = null;
      contactError = null;
    });
    try {
      await widget.session.register(
        email: email.text.trim(),
        password: password.text,
        fullName: fullName.text.trim(),
        address: address.text.trim(),
        barangayId: barangayId,
        contactNumber: contactNumber,
        purok: purok.text.trim(),
        birthdate: birthdate.text.trim(),
        consentVersion: privacyConsentVersion,
      );
    } on ApiException catch (e) {
      setState(() => error = e.message);
    } catch (_) {
      setState(() => error = 'Could not reach the server. Is the API running?');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Barangay picker: the one field the resident cannot fill in later.
  Widget _barangayPicker() {
    final c = AppColors.of(context);
    if (loadingBarangays) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 14),
        child: Center(child: SizedBox(height: 18, width: 18,
            child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }
    if (barangayError != null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 15),
        child: Row(
          children: [
            Expanded(
              child: Text(barangayError!,
                  style: TextStyle(fontSize: AppTokens.fsSmall, color: c.red)),
            ),
            TextButton(onPressed: _loadBarangays, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_openBarangays.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 15),
        child: Text(
          'No barangay is accepting registrations yet. Please check back soon.',
          style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Barangay',
              style: TextStyle(
                  fontSize: AppTokens.fsSmall,
                  fontWeight: FontWeight.w700,
                  color: c.inkSoft)),
          const SizedBox(height: 7),
          DropdownButtonFormField<int>(
            initialValue: _barangayId,
            isExpanded: true,
            decoration: const InputDecoration(hintText: 'Select your barangay'),
            items: [
              for (final b in _openBarangays)
                DropdownMenuItem<int>(
                  value: b['id'] as int,
                  child: Text(b['name'] as String,
                      overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) => setState(() => _barangayId = value),
          ),
          if (_closedCount > 0) ...[
            const SizedBox(height: 6),
            Text(
              _closedCount == 1
                  ? '1 more barangay in Cabadbaran City is not open yet.'
                  : '$_closedCount more barangays in Cabadbaran City are not open yet.',
              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    // Same section stagger as the login form — both auth screens share the
    // resident home's entrance grammar.
    return ResponsiveAuthCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          SoftRise(child: const FlowLogo()),
          const SizedBox(height: 20),
          SoftRise(
            delay: 60.ms,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Eyebrow('Create account'),
                Text('Join BarangayFlow',
                    style: TextStyle(
                        fontSize: 25, fontWeight: FontWeight.w800)),
                Text('One account for all your document requests.',
                    style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SoftRise(
            delay: 100.ms,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _field(fullName, 'Full name', 'Juan Dela Cruz'),
                _barangayPicker(),
                _field(email, 'Email', 'you@example.com',
                    keyboard: TextInputType.emailAddress),
                _field(password, 'Password (min. 8 characters)', '••••••••',
                    obscure: true),
                _field(address, 'Address', 'House no., street, barangay'),
                _field(
                    contact, 'Contact number (optional)', ContactNumber.example,
                    keyboard: TextInputType.phone,
                    errorText: contactError,
                    onChanged: (_) {
                      if (contactError != null) {
                        setState(() => contactError = null);
                      }
                    }),
                _field(purok, 'Purok / sitio (optional)', 'Purok 3'),
                _field(birthdate, 'Birthdate (optional)', 'YYYY-MM-DD',
                    keyboard: TextInputType.datetime),
              ],
            ),
          ),
          SoftRise(
            delay: 150.ms,
            child: _consentRow(),
          ),
          if (error != null) ...[
            const SizedBox(height: 4),
            SoftRise(child: _ErrorBox(message: error!)),
          ],
          const SizedBox(height: 16),
          SoftRise(
            delay: 180.ms,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                busy
                    ? const Center(child: CircularProgressIndicator())
                    : FlowButton(
                        label: 'Create account', full: true, onTap: _register),
                Center(
                  child: TextButton(
                    onPressed: widget.onSwitch,
                    child: Text('Already have an account? Sign in',
                        style: TextStyle(
                            fontSize: AppTokens.fsSmall,
                            fontWeight: FontWeight.w700,
                            color: c.primary)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Consent is recorded, not assumed: the checkbox gates registration and the
  /// version string travels to the server with it.
  Widget _consentRow() {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => consent = !consent),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: consent,
                  onChanged: (v) => setState(() => consent = v ?? false),
                  visualDensity: VisualDensity.compact,
                  // The sentence beside the box is a separate semantics node,
                  // so the box itself has to say what it agrees to — an
                  // unnamed checkbox is a blind dead end at the one point in
                  // the app where consent is legally recorded.
                  semanticLabel: 'I agree to the privacy notice',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'I agree that this barangay may keep the details I send to '
                  'process my requests, and that my identity may be checked. '
                  'I can ask for my data to be deleted.',
                  style: TextStyle(fontSize: 12, height: 1.45, color: c.muted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(TextEditingController controller, String label, String hint,
      {bool obscure = false,
      TextInputType? keyboard,
      String? errorText,
      ValueChanged<String>? onChanged}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: AppTokens.fsSmall,
                  fontWeight: FontWeight.w700,
                  color: AppColors.of(context).inkSoft)),
          const SizedBox(height: 7),
          TextField(
            controller: controller,
            obscureText: obscure,
            keyboardType: keyboard,
            onChanged: onChanged,
            decoration: InputDecoration(hintText: hint, errorText: errorText),
          ),
        ],
      ),
    );
  }
}
