// Welcome + Login and Registration, drawn in the prototype's style.
// No network calls happen until the user taps a button, so widget tests
// and offline boots stay fast.
import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/phone_shell.dart';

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
    return PhoneShell(
      child: showRegister
          ? RegisterScreen(
              session: widget.session,
              onSwitch: () => setState(() => showRegister = false),
            )
          : LoginScreen(
              session: widget.session,
              onSwitch: () => setState(() => showRegister = true),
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
  final email = TextEditingController(text: 'maria.santos@example.com');
  final password = TextEditingController(text: 'Resident123!');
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
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 70, 26, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FlowLogo(),
          const SizedBox(height: 24),
          const Eyebrow('Welcome back'),
          const Text('Sign in',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
          const Text('Track your barangay requests with ease.',
              style: TextStyle(fontSize: 13, color: AppTokens.muted)),
          const SizedBox(height: 24),
          const Text('Email',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF344255))),
          const SizedBox(height: 7),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(hintText: 'you@example.com'),
          ),
          const SizedBox(height: 17),
          const Text('Password',
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF344255))),
          const SizedBox(height: 7),
          TextField(
            controller: password,
            obscureText: true,
            decoration: const InputDecoration(hintText: 'Your password'),
            onSubmitted: (_) => _signIn(),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTokens.redSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline,
                      color: AppTokens.red, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(error!,
                        style: const TextStyle(
                            fontSize: 12, color: AppTokens.red)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          busy
              ? const Center(child: CircularProgressIndicator())
              : FlowButton(label: 'Sign in', full: true, onTap: _signIn),
          const SizedBox(height: 8),
          Center(
            child: TextButton(
              onPressed: widget.onSwitch,
              child: const Text("No account yet? Create one",
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTokens.primary)),
            ),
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
  bool busy = false;
  String? error;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    fullName.dispose();
    address.dispose();
    contact.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.session.register(
        email: email.text.trim(),
        password: password.text,
        fullName: fullName.text.trim(),
        address: address.text.trim(),
        contactNumber: contact.text.trim(),
      );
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
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 56, 26, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FlowLogo(),
          const SizedBox(height: 20),
          const Eyebrow('Create account'),
          const Text('Join BarangayFlow',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
          const Text('One account for all your document requests.',
              style: TextStyle(fontSize: 13, color: AppTokens.muted)),
          const SizedBox(height: 20),
          _field(fullName, 'Full name', 'Juan Dela Cruz'),
          _field(email, 'Email', 'you@example.com',
              keyboard: TextInputType.emailAddress),
          _field(password, 'Password (min. 8 characters)', '••••••••',
              obscure: true),
          _field(address, 'Address', 'House no., street, barangay'),
          _field(contact, 'Contact number (optional)', '09xx xxx xxxx',
              keyboard: TextInputType.phone),
          if (error != null) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTokens.redSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline,
                      color: AppTokens.red, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(error!,
                        style: const TextStyle(
                            fontSize: 12, color: AppTokens.red)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          busy
              ? const Center(child: CircularProgressIndicator())
              : FlowButton(
                  label: 'Create account', full: true, onTap: _register),
          Center(
            child: TextButton(
              onPressed: widget.onSwitch,
              child: const Text('Already have an account? Sign in',
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTokens.primary)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController controller, String label, String hint,
      {bool obscure = false, TextInputType? keyboard}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF344255))),
          const SizedBox(height: 7),
          TextField(
            controller: controller,
            obscureText: obscure,
            keyboardType: keyboard,
            decoration: InputDecoration(hintText: hint),
          ),
        ],
      ),
    );
  }
}
