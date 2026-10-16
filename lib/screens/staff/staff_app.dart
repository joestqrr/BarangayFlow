// Staff shell: auth gate (live API) + sidebar navigation.
// Role routing: signed-out -> staff sign-in; resident role -> blocked screen
// (backend RBAC remains the real enforcer); staff/admin -> dashboard.
import 'package:flutter/material.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/common.dart';
import 'staff_chrome.dart';
import 'staff_manage.dart';
import 'staff_pages.dart';

/// Entry point used by main.dart. Keeps the demo persona toggle untouched —
/// this gate only checks the signed-in account's server-side role.
class StaffRoot extends StatelessWidget {
  const StaffRoot({super.key, required this.session});
  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: session,
      builder: (context, _) {
        if (!session.loaded) {
          return const Center(child: CircularProgressIndicator());
        }
        if (!session.isSignedIn) {
          return StaffLoginScreen(session: session);
        }
        if (session.role == 'resident') {
          return _ResidentBlocked(session: session);
        }
        return StaffApp(session: session);
      },
    );
  }
}

class _ResidentBlocked extends StatelessWidget {
  const _ResidentBlocked({required this.session});
  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460),
        margin: const EdgeInsets.all(32),
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: AppTokens.redSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.shield_outlined,
                  size: 30, color: AppTokens.red),
            ),
            const SizedBox(height: 16),
            const Text('Staff area only',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            const Text(
              'This resident account cannot open staff tools. '
              'Access is enforced by the API, not just hidden navigation. '
              'Sign in with a staff account instead.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppTokens.muted),
            ),
            const SizedBox(height: 18),
            FlowButton(
              label: 'Sign out',
              full: true,
              onTap: () => session.signOut(),
            ),
          ],
        ),
      ),
    );
  }
}

class StaffLoginScreen extends StatefulWidget {
  const StaffLoginScreen({super.key, required this.session});
  final AuthSession session;

  @override
  State<StaffLoginScreen> createState() => _StaffLoginScreenState();
}

class _StaffLoginScreenState extends State<StaffLoginScreen> {
  final email = TextEditingController(text: 'alex.rivera@example.com');
  final password = TextEditingController(text: 'Staff123!');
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
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          padding: const EdgeInsets.all(32),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: AppTokens.primaryDark.withValues(alpha: 0.08),
                blurRadius: 40,
                offset: const Offset(0, 16),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const FlowLogo(),
              const SizedBox(height: 24),
              const Eyebrow('Staff sign in'),
              const Text('Barangay dashboard',
                  style: TextStyle(fontSize: 25, fontWeight: FontWeight.w800)),
              const Text('Review and process resident requests.',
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
                decoration: const InputDecoration(hintText: 'staff@example.com'),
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
              const Text(
                'Provisioned accounts only — residents cannot self-register as staff.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 11, color: AppTokens.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Staff navigation: view name plus optional request/resident ids.
typedef StaffNav = void Function(String view, {int? requestId, int? residentId});

class StaffApp extends StatefulWidget {
  const StaffApp({super.key, required this.session});
  final AuthSession session;

  @override
  State<StaffApp> createState() => _StaffAppState();
}

class _StaffAppState extends State<StaffApp> {
  String view = 'overview';
  int? requestId;
  int? residentId;
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  void go(String v, {int? requestId, int? residentId}) => setState(() {
        view = v;
        this.requestId = requestId;
        this.residentId = residentId;
      });

  void _goAndCloseDrawer(String v) {
    go(v);
    _scaffoldKey.currentState?.closeDrawer();
  }

  String get headerTitle {
    switch (view) {
      case 'requests':
        return 'Requests';
      case 'review':
        return 'Request review';
      case 'residents':
        return 'Residents';
      case 'resident-detail':
        return 'Resident profile';
      case 'documents':
        return 'Document Types';
      case 'reports':
        return 'Reports';
      case 'staff':
        return 'Staff & Roles';
      case 'audit':
        return 'Audit Logs';
      case 'settings':
        return 'Settings';
      default:
        return 'Good morning, ${widget.session.displayName}';
    }
  }

  String get headerSub {
    switch (view) {
      case 'requests':
        return 'Review, process, and track document requests.';
      case 'review':
        return 'Details, attachments, and review actions.';
      case 'residents':
      case 'resident-detail':
        return 'Search resident profiles and view their request history.';
      case 'documents':
        return 'Manage requirements, fees, and processing information.';
      case 'reports':
        return 'Monitor service volume and completion trends.';
      case 'staff':
        return 'Provision staff accounts (admin only).';
      case 'audit':
        return 'Staff decisions and admin changes (admin only).';
      case 'settings':
        return 'Your signed-in account.';
      default:
        return 'Here\u2019s what\u2019s happening in Barangay Mabini today.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = widget.session.authed();
    final isAdmin = widget.session.role == 'admin';
    Widget body;
    switch (view) {
      case 'requests':
        body = StaffRequestsPage(api: api, onNavigate: go);
        break;
      case 'review':
        body = StaffReviewPage(
            api: api, requestId: requestId ?? 0, onNavigate: go);
        break;
      case 'residents':
        body = ResidentsPage(api: api, onNavigate: go);
        break;
      case 'resident-detail':
        body = ResidentDetailPage(
            api: api, residentId: residentId ?? 0, onNavigate: go);
        break;
      case 'documents':
        body = DocumentsPage(api: api, isAdmin: isAdmin);
        break;
      case 'reports':
        body = ReportsPage(api: api);
        break;
      case 'staff':
        body = StaffManagePage(api: api, isAdmin: isAdmin);
        break;
      case 'audit':
        body = AuditPage(api: api, isAdmin: isAdmin);
        break;
      case 'settings':
        body = StaffSettings(session: widget.session);
        break;
      default:
        body = StaffOverview(api: api, onNavigate: go);
    }

    final wide = MediaQuery.of(context).size.width > 760;
    Widget sidebar({required ValueChanged<String> onNavigate}) => StaffSidebar(
          active: view,
          onNavigate: onNavigate,
          displayName: _staffName(),
          roleLabel: isAdmin ? 'Administrator' : 'Barangay Staff',
          onSignOut: () => widget.session.signOut(),
        );
    final content = Column(
      children: [
        if (view == 'review')
          _ReviewHeader(
            api: api,
            requestId: requestId ?? 0,
            onBack: () => go('requests'),
            onDone: () => go('requests'),
          )
        else
          StaffHeader(
            title: headerTitle,
            subtitle: headerSub,
            onMenu: wide
                ? null
                : () => _scaffoldKey.currentState?.openDrawer(),
          ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: body),
              const Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.shield_outlined,
                            size: 14, color: Color(0xFF7C8791)),
                        SizedBox(width: 6),
                        Text(
                            'Resident accounts cannot open this page \u2014 enforced by API, not just hidden navigation.',
                            style: TextStyle(
                                fontSize: 9,
                                color: Color(0xFF7C8791))),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return Row(
      children: [
        if (wide) sidebar(onNavigate: (v) => go(v)),
        Expanded(
          child: Scaffold(
            key: _scaffoldKey,
            backgroundColor: Colors.transparent,
            drawer: wide
                ? null
                : Drawer(
                    child: sidebar(onNavigate: _goAndCloseDrawer),
                  ),
            body: content,
          ),
        ),
      ],
    );
  }

  String _staffName() {
    final email = widget.session.user?['email'] as String? ?? '';
    if (email.isNotEmpty) {
      final handle = email.split('@').first;
      final parts = handle.split(RegExp(r'[._-]+'));
      return parts
          .map((p) => p.isEmpty ? '' : p[0].toUpperCase() + p.substring(1))
          .join(' ');
    }
    return 'Staff';
  }
}

class _ReviewHeader extends StatefulWidget {
  const _ReviewHeader(
      {required this.api,
      required this.requestId,
      required this.onBack,
      required this.onDone});
  final ApiClient api;
  final int requestId;
  final VoidCallback onBack;
  final VoidCallback onDone;

  @override
  State<_ReviewHeader> createState() => _ReviewHeaderState();
}

class _ReviewHeaderState extends State<_ReviewHeader> {
  String ref = '';
  String doc = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await widget.api.get('/api/requests/${widget.requestId}');
      final data = Map<String, dynamic>.from(res['data'] as Map);
      if (mounted) {
        setState(() {
          ref = '${data['reference_number']}';
          doc = '${data['document_type']}';
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 16),
      color: Colors.white,
      child: Row(
        children: [
          IconButton(onPressed: widget.onBack, icon: const Icon(Icons.arrow_back)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('REQUEST ${ref.isEmpty ? '…' : ref}',
                    style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF5146D8),
                        letterSpacing: 0.8)),
                Text(doc.isEmpty ? 'Loading…' : doc,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          OutlinedButton.icon(
              onPressed: widget.onDone,
              icon: const Icon(Icons.check, size: 18),
              label: const Text('Back to queue')),
        ],
      ),
    );
  }
}
