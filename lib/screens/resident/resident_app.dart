// Resident shell: switches views inside PhoneShell, backed by the live API.
// Navigation carries optional doc/request ids for detail flows.
import 'package:flutter/material.dart';

import '../../api/auth_session.dart';
import '../../widgets/phone_shell.dart';
import 'auth_screens.dart';
import 'resident_flow.dart';
import 'resident_home.dart';
import 'resident_lists.dart';

/// Resident navigation: view name plus optional doc/request ids.
typedef ResidentNav = void Function(
  String view, {
  int? docId,
  int? requestId,
  String? refNo,
});

class ResidentRoot extends StatelessWidget {
  const ResidentRoot({super.key, required this.session});
  final AuthSession session;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: session,
      builder: (_, child) {
        if (!session.loaded) {
          return const PhoneShell(
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (!session.isSignedIn) {
          return AuthGate(session: session);
        }
        return ResidentApp(session: session);
      },
    );
  }
}

class ResidentApp extends StatefulWidget {
  const ResidentApp({super.key, required this.session});
  final AuthSession session;

  @override
  State<ResidentApp> createState() => _ResidentAppState();
}

class _ResidentAppState extends State<ResidentApp> {
  String view = 'home';
  int? docId;
  int? requestId;
  String? refNo;

  void go(String v, {int? docId, int? requestId, String? refNo}) {
    setState(() {
      view = v;
      this.docId = docId;
      this.requestId = requestId;
      this.refNo = refNo;
    });
  }

  String get nav {
    if (view == 'requests' || view == 'detail') return 'requests';
    if (view == 'profile') return 'profile';
    return 'home';
  }

  bool get fullBleed => view == 'success';

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final api = session.authed();
    Widget body;
    switch (view) {
      case 'requirements':
        body = RequirementsScreen(
          api: api,
          docId: docId ?? 0,
          onNavigate: go,
        );
        break;
      case 'form':
        body = RequestFormScreen(api: api, docId: docId ?? 0, onNavigate: go);
        break;
      case 'success':
        body = SuccessScreen(refNo: refNo ?? '', onNavigate: go);
        break;
      case 'requests':
        body = RequestListScreen(api: api, onNavigate: go);
        break;
      case 'detail':
        body = RequestDetailScreen(api: api, requestId: requestId ?? 0, onNavigate: go);
        break;
      case 'notifications':
        body = NotificationsScreen(api: api, onNavigate: go);
        break;
      case 'profile':
        body = ProfileScreen(session: session, onNavigate: go);
        break;
      default:
        body = ResidentHome(session: session, api: api, onNavigate: go);
    }
    return PhoneShell(
      bottomNav: fullBleed
          ? null
          : ResidentBottomNav(active: nav, onNavigate: (k) {
              if (k == 'home') go('home');
              if (k == 'requests') go('requests');
              if (k == 'profile') go('profile');
            }),
      child: body,
    );
  }
}
