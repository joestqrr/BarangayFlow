// My Requests + Detail + Notifications + Profile — prototype copy.
import 'package:flutter/material.dart';
import '../../data/mock_data.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/phone_shell.dart';

class RequestListScreen extends StatefulWidget {
  const RequestListScreen({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;
  @override
  State<RequestListScreen> createState() => _RequestListScreenState();
}

class _RequestListScreenState extends State<RequestListScreen> {
  String filter = 'All';
  @override
  Widget build(BuildContext context) {
    final visible = filter == 'All'
        ? MockData.requests.take(3).toList()
        : MockData.requests.where((r) => r.status.label == filter).take(3).toList();
    return Column(
      children: [
        MobileHeader(
            title: 'My Requests',
            onNotifications: () => widget.onNavigate('notifications')),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    hintText: 'Search reference number',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: Colors.white,
                  ),
                ),
                const SizedBox(height: 14),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final f in ['All', 'Submitted', 'Under Review', 'Processing'])
                        GestureDetector(
                          onTap: () => setState(() => filter = f),
                          child: Container(
                            margin: const EdgeInsets.only(right: 7),
                            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                            decoration: BoxDecoration(
                              color: filter == f ? AppTokens.primarySoft : Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(
                                color: filter == f
                                    ? const Color(0xFFA7C7ED)
                                    : AppTokens.border,
                              ),
                            ),
                            child: Text(f,
                                style: TextStyle(
                                    fontSize: 10,
                                    color: filter == f ? AppTokens.primary : AppTokens.muted,
                                    fontWeight: filter == f
                                        ? FontWeight.w700
                                        : FontWeight.w400)),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                for (final r in visible)
                  GestureDetector(
                    onTap: () => widget.onNavigate('detail'),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: AppTokens.primaryDark.withValues(alpha: 0.07),
                            blurRadius: 26,
                            offset: const Offset(0, 9),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                decoration: BoxDecoration(
                                  color: AppTokens.primarySoft,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(Icons.description_outlined,
                                    color: AppTokens.primary, size: 20),
                              ),
                              StatusChip(r.status),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(r.type,
                              style: const TextStyle(
                                  fontSize: 13, fontWeight: FontWeight.w700)),
                          Text(r.ref,
                              style: const TextStyle(
                                  fontSize: 10, color: AppTokens.muted)),
                          const SizedBox(height: 11),
                          Container(
                            padding: const EdgeInsets.only(top: 9),
                            decoration: const BoxDecoration(
                              border: Border(
                                  top: BorderSide(color: Color(0xFFEDF0F3))),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text('Updated ${r.updated}',
                                    style: const TextStyle(
                                        fontSize: 10, color: AppTokens.muted)),
                                const Icon(Icons.chevron_right,
                                    size: 18, color: AppTokens.muted),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class RequestDetailScreen extends StatelessWidget {
  const RequestDetailScreen({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MobileHeader(
            title: 'Request details',
            back: true,
            onBack: () => onNavigate('requests')),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Eyebrow('Reference number'),
                              Text(MockData.ref,
                                  style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800)),
                            ],
                          ),
                          const StatusChip(ReqStatus.underReview),
                        ],
                      ),
                      const Divider(height: 28),
                      const Text('Document',
                          style: TextStyle(fontSize: 10, color: AppTokens.muted)),
                      const Text('Barangay Clearance',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 5),
                      const Text('Purpose',
                          style: TextStyle(fontSize: 10, color: AppTokens.muted)),
                      const Text('Employment requirement',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Request timeline',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                      const Text('Last updated March 18, 2026',
                          style: TextStyle(fontSize: 10, color: AppTokens.muted)),
                      const SizedBox(height: 12),
                      _tl(true, true, Icons.search, 'Under Review',
                          'Mar 18, 2026 \u00b7 10:24 AM', 'Your request is being checked by staff.'),
                      _tl(true, false, Icons.check, 'Submitted',
                          'Mar 18, 2026 \u00b7 9:12 AM', null),
                      _tl(false, false, null, 'Processing', null, null),
                      _tlLast('Ready for Pickup'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTokens.primarySoft,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.notifications_active,
                          color: AppTokens.primaryDark),
                      SizedBox(width: 9),
                      Expanded(
                        child: Text(
                            'We\u2019ll send you an alert here as soon as your request moves forward.',
                            style: TextStyle(
                                fontSize: 11, color: AppTokens.primaryDark)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _tl(bool done, bool current, IconData? icon, String title,
      String? sub, String? note) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: current ? AppTokens.primary : Colors.white,
                shape: BoxShape.circle,
                border: Border.all(
                    color: current || done
                        ? AppTokens.primary
                        : const Color(0xFFCBD3DB),
                    width: 2),
              ),
              child: icon == null
                  ? null
                  : Icon(icon,
                      size: 14,
                      color: current ? Colors.white : AppTokens.primary),
            ),
            Container(width: 2, height: 37, color: const Color(0xFFDCE2E8)),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: done || current
                          ? AppTokens.ink
                          : const Color(0xFF71808D))),
              if (sub != null)
                Text(sub,
                    style: const TextStyle(fontSize: 9, color: AppTokens.muted)),
              if (note != null)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(note,
                      style: const TextStyle(
                          fontSize: 10, color: AppTokens.muted)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tlLast(String title) => Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFCBD3DB), width: 2),
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          Text(title,
              style: const TextStyle(fontSize: 12, color: Color(0xFF71808D))),
        ],
      );
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MobileHeader(
            title: 'Notifications',
            back: true,
            onBack: () => onNavigate('home')),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Eyebrow('Today'),
                    Text('Mark all as read',
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTokens.primary)),
                  ],
                ),
                const SizedBox(height: 8),
                _notif(
                    true,
                    Icons.manage_search,
                    AppTokens.primary,
                    AppTokens.primarySoft,
                    'Request is under review',
                    'Your Barangay Clearance request is now being reviewed by staff.',
                    '10 minutes ago'),
                _notif(
                    false,
                    Icons.task_alt,
                    AppTokens.green,
                    AppTokens.greenSoft,
                    'Residency certificate completed',
                    'Your previous request was marked as completed.',
                    'Mar 2, 2026'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _notif(bool unread, IconData icon, Color fg, Color bg, String t,
      String p, String s) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 4),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTokens.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
                color: bg, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: fg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(t,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                    if (unread)
                      Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                              color: AppTokens.primary,
                              shape: BoxShape.circle)),
                  ],
                ),
                Text(p,
                    style:
                        const TextStyle(fontSize: 11, color: AppTokens.muted)),
                Text(s,
                    style:
                        const TextStyle(fontSize: 9, color: AppTokens.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const MobileHeader(title: 'Profile'),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 31,
                  backgroundColor: Color(0xFFE3E0FF),
                  child: Text('MS',
                      style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppTokens.primaryDark)),
                ),
                const SizedBox(height: 8),
                const Text('Maria Santos',
                    style:
                        TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                const Text('maria.santos@example.com',
                    style: TextStyle(fontSize: 11, color: AppTokens.muted)),
                const SizedBox(height: 12),
                FlowButton(
                    label: 'Edit profile',
                    icon: Icons.edit,
                    secondary: true,
                    onTap: () {}),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    children: [
                      _row(Icons.home_outlined, 'Address',
                          '18 Sampaguita St., Brgy. Mabini'),
                      const Divider(height: 1),
                      _row(Icons.phone_outlined, 'Contact number',
                          '0917 123 4567'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                for (final s in [
                  (Icons.lock_outline, 'Change password', false),
                  (Icons.help_outline, 'Help & support', false),
                  (Icons.logout, 'Log out', true),
                ])
                  Container(
                    decoration: const BoxDecoration(
                      border: Border(
                          bottom: BorderSide(color: AppTokens.border)),
                    ),
                    child: ListTile(
                      leading: Icon(s.$1,
                          color: s.$3 ? AppTokens.red : const Color(0xFF34465A)),
                      title: Text(s.$2,
                          style: TextStyle(
                              fontSize: 12,
                              color: s.$3
                                  ? AppTokens.red
                                  : const Color(0xFF34465A))),
                      trailing: const Icon(Icons.chevron_right,
                          color: AppTokens.muted),
                      onTap: () {},
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _row(IconData icon, String small, String strong) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            Icon(icon, color: AppTokens.primary),
            const SizedBox(width: 11),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(small,
                    style:
                        const TextStyle(fontSize: 9, color: AppTokens.muted)),
                Text(strong,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
      );
}
