// Staff shell: sidebar + header + view switch, prototype copy.
import 'package:flutter/material.dart';
import 'staff_chrome.dart';
import 'staff_pages.dart';

class StaffApp extends StatefulWidget {
  const StaffApp({super.key});
  @override
  State<StaffApp> createState() => _StaffAppState();
}

class _StaffAppState extends State<StaffApp> {
  String view = 'overview';
  void go(String v) => setState(() => view = v);

  String get headerTitle {
    switch (view) {
      case 'requests':
        return 'Requests';
      case 'review':
        return 'Request ${'BF-2026-000123'}';
      case 'residents':
        return 'Residents';
      case 'documents':
        return 'Document Types';
      case 'reports':
        return 'Reports';
      default:
        return 'Good morning, Alex';
    }
  }

  String get headerSub {
    switch (view) {
      case 'requests':
        return 'Review, process, and track document requests.';
      case 'review':
        return 'Barangay Clearance \u00b7 Under Review';
      default:
        return 'Here\u2019s what\u2019s happening in Barangay Mabini today.';
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    switch (view) {
      case 'requests':
        body = StaffRequestsPage(onNavigate: go);
        break;
      case 'review':
        body = StaffReviewPage(onNavigate: go);
        break;
      case 'residents':
      case 'documents':
      case 'reports':
        body = StaffPlaceholder(view: view);
        break;
      default:
        body = StaffOverview(onNavigate: go);
    }

    final wide = MediaQuery.of(context).size.width > 760;
    return Row(
      children: [
        if (wide) StaffSidebar(active: view, onNavigate: go),
        Expanded(
          child: Column(
            children: [
              if (view == 'review')
                _ReviewHeader(onBack: () => go('requests'), onApprove: () {})
              else
                StaffHeader(title: headerTitle, subtitle: headerSub),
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
          ),
        ),
      ],
    );
  }
}

class _ReviewHeader extends StatelessWidget {
  const _ReviewHeader({required this.onBack, required this.onApprove});
  final VoidCallback onBack;
  final VoidCallback onApprove;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 16),
      color: Colors.white,
      child: Row(
        children: [
          IconButton(onPressed: onBack, icon: const Icon(Icons.arrow_back)),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('REQUEST BF-2026-000123',
                    style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF5146D8),
                        letterSpacing: 0.8)),
                Text('Barangay Clearance',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          OutlinedButton.icon(
              onPressed: () {},
              icon: const Icon(Icons.more_horiz, size: 18),
              label: const Text('More')),
          const SizedBox(width: 8),
          FilledButton.icon(
              onPressed: onApprove,
              icon: const Icon(Icons.play_arrow, size: 18),
              label: const Text('Approve for processing')),
        ],
      ),
    );
  }
}
