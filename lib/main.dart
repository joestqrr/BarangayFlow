// BarangayFlow resident app (Phase 6: live API) + staff mock (Phase 7).
// Persona toggle mirrors the prototype switch (demo only; real RBAC
// is enforced by the backend, never by this client toggle).
import 'package:flutter/material.dart';

import 'api/auth_session.dart';
import 'screens/resident/resident_app.dart';
import 'screens/staff/staff_app.dart';
import 'theme/app_tokens.dart';
import 'widgets/common.dart';

void main() {
  runApp(const BarangayFlowApp());
}

class BarangayFlowApp extends StatefulWidget {
  const BarangayFlowApp({super.key});
  @override
  State<BarangayFlowApp> createState() => _BarangayFlowAppState();
}

class _BarangayFlowAppState extends State<BarangayFlowApp> {
  String persona = 'resident';
  late final AuthSession session;

  @override
  void initState() {
    super.initState();
    session = AuthSession();
    session.addListener(_refresh);
    session.load();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    session.removeListener(_refresh);
    session.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BarangayFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTokens.theme(),
      home: Scaffold(
        backgroundColor: AppTokens.canvas,
        body: Stack(
          children: [
            Positioned.fill(
              child: persona == 'resident'
                  ? Container(
                      decoration: const BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0, -0.8),
                          radius: 1.2,
                          colors: [
                            Colors.white,
                            Color(0xFFEEF4FC),
                            Color(0xFFE5EDF7),
                          ],
                        ),
                      ),
                      child: Center(
                        child: SingleChildScrollView(
                          padding:
                              const EdgeInsets.symmetric(vertical: 88),
                          child: ResidentRoot(session: session),
                        ),
                      ),
                    )
                  : StaffRoot(session: session),
            ),
            Positioned(
              top: 20,
              left: 0,
              right: 0,
              child: Center(
                child: PersonaSwitch(
                  persona: persona,
                  onChange: (p) => setState(() => persona = p),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
