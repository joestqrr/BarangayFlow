// BarangayFlow MVP prototype — exact Flutter copy of Figma web export.
// Persona toggle mirrors prototype .persona-switch (demo only; real RBAC
// enforced by backend in Phase 4, never by client toggle alone).
import 'package:flutter/material.dart';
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
                      child: const Center(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.symmetric(vertical: 88),
                          child: ResidentApp(),
                        ),
                      ),
                    )
                  : const StaffApp(),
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
