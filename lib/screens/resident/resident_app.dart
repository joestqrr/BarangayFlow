// Resident shell: switches the 8 views inside PhoneShell.
import 'package:flutter/material.dart';
import '../../widgets/phone_shell.dart';
import 'resident_home.dart';
import 'resident_flow.dart';
import 'resident_lists.dart';

class ResidentApp extends StatefulWidget {
  const ResidentApp({super.key});
  @override
  State<ResidentApp> createState() => _ResidentAppState();
}

class _ResidentAppState extends State<ResidentApp> {
  String view = 'home';
  void go(String v) => setState(() => view = v);

  String get nav {
    if (view == 'requests' || view == 'detail') return 'requests';
    if (view == 'profile') return 'profile';
    return 'home';
  }

  bool get fullBleed => view == 'success';

  @override
  Widget build(BuildContext context) {
    Widget body;
    switch (view) {
      case 'requirements':
        body = RequirementsScreen(onNavigate: go);
        break;
      case 'form':
        body = RequestFormScreen(onNavigate: go);
        break;
      case 'success':
        body = SuccessScreen(onNavigate: go);
        break;
      case 'requests':
        body = RequestListScreen(onNavigate: go);
        break;
      case 'detail':
        body = RequestDetailScreen(onNavigate: go);
        break;
      case 'notifications':
        body = NotificationsScreen(onNavigate: go);
        break;
      case 'profile':
        body = ProfileScreen(onNavigate: go);
        break;
      default:
        body = ResidentHome(onNavigate: go);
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
