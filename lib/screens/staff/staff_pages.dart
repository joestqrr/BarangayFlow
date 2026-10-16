// Staff Overview + Requests + Review — prototype copy.
import 'package:flutter/material.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/common.dart';
import 'staff_chrome.dart';

class StaffOverview extends StatelessWidget {
  const StaffOverview({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;
  @override
  Widget build(BuildContext context) {
    final metrics = [
      (Icons.inbox_outlined, 'New submitted', '12', '+3 today'),
      (Icons.manage_search_outlined, 'Under review', '8', '4 due today'),
      (Icons.pending_actions_outlined, 'Processing', '15', 'On schedule'),
      (Icons.inventory_2_outlined, 'Ready for pickup', '6', '2 notified today'),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(38, 30, 38, 30),
      child: SoftRise(
        child: Column(
          children: [
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate:
                  const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                crossAxisSpacing: 18,
                mainAxisSpacing: 18,
                mainAxisExtent: 150,
              ),
              itemCount: 4,
              itemBuilder: (_, i) {
                final m = metrics[i];
                return Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: AppTokens.primarySoft,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(m.$1,
                                color: AppTokens.primary),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 5),
                            decoration: BoxDecoration(
                              color: AppTokens.greenSoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(m.$4,
                                style: const TextStyle(
                                    fontSize: 9,
                                    color: AppTokens.green)),
                          ),
                        ],
                      ),
                      const Spacer(),
                      Text(m.$3,
                          style: const TextStyle(
                              fontSize: 27,
                              fontWeight: FontWeight.w800)),
                      Text(m.$2,
                          style: const TextStyle(
                              fontSize: 11, color: AppTokens.muted)),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, c) {
                final wide = c.maxWidth > 900;
                final table = Panel(
                  title: 'Outstanding requests',
                  subtitle:
                      'Requests that need your team\u2019s attention',
                  action: FlowButton(
                      label: 'View all',
                      icon: Icons.arrow_forward,
                      secondary: true,
                      onTap: () => onNavigate('requests')),
                  child: StaffTable(
                      compact: true,
                      onOpen: () => onNavigate('review')),
                );
                final types = Panel(
                  title: 'Requests by type',
                  subtitle: 'Last 30 days',
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
                    child: Column(
                      children: [
                        for (final t in [
                          ('Barangay Clearance', '42', 0.72),
                          ('Certificate of Residency', '28', 0.48),
                          ('Certificate of Indigency', '17', 0.31),
                        ])
                          Padding(
                            padding:
                                const EdgeInsets.only(top: 14),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(t.$1,
                                        style: const TextStyle(
                                            fontSize: 10)),
                                    Text(t.$2,
                                        style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700)),
                                  ],
                                ),
                                const SizedBox(height: 7),
                                ClipRRect(
                                  borderRadius:
                                      BorderRadius.circular(5),
                                  child: LinearProgressIndicator(
                                    value: t.$3,
                                    minHeight: 6,
                                    backgroundColor:
                                        const Color(0xFFEDF1F5),
                                    color: AppTokens.primary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Container(
                          margin:
                              const EdgeInsets.only(top: 18),
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: AppTokens.primarySoft,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: const Row(
                            mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.trending_up,
                                      size: 16,
                                      color: AppTokens.primaryDark),
                                  SizedBox(width: 5),
                                  Text('Total this month',
                                      style: TextStyle(
                                          fontSize: 10,
                                          color:
                                              AppTokens.primaryDark)),
                                ],
                              ),
                              Text('87 requests',
                                  style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color:
                                          AppTokens.primaryDark)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
                if (!wide) return Column(children: [table]);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 22, child: table),
                    const SizedBox(width: 16),
                    Expanded(flex: 8, child: types),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class StaffRequestsPage extends StatefulWidget {
  const StaffRequestsPage({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;
  @override
  State<StaffRequestsPage> createState() => _StaffRequestsPageState();
}

class _StaffRequestsPageState extends State<StaffRequestsPage> {
  String filter = 'All';
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(38, 24, 38, 30),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final t in [
                        'All',
                        'Submitted',
                        'Under Review',
                        'Processing',
                        'Ready'
                      ])
                        GestureDetector(
                          onTap: () =>
                              setState(() => filter = t),
                          child: Container(
                            padding:
                                const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 10),
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: filter == t
                                      ? AppTokens.primary
                                      : Colors.transparent,
                                  width: 2,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                Text(t,
                                    style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: filter == t
                                            ? FontWeight.w800
                                            : FontWeight.w400,
                                        color: filter == t
                                            ? AppTokens.primary
                                            : AppTokens.muted)),
                                if (t == 'All')
                                  Container(
                                    margin:
                                        const EdgeInsets.only(
                                            left: 5),
                                    padding: const EdgeInsets
                                        .symmetric(
                                        horizontal: 5,
                                        vertical: 2),
                                    decoration: BoxDecoration(
                                      color:
                                          AppTokens.primarySoft,
                                      borderRadius:
                                          BorderRadius.circular(
                                              8),
                                    ),
                                    child: const Text('41',
                                        style: TextStyle(
                                            fontSize: 8)),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              FlowButton(
                  label: 'Filters',
                  icon: Icons.filter_list,
                  secondary: true,
                  onTap: () {}),
              const SizedBox(width: 8),
              FlowButton(
                  label: 'New request',
                  icon: Icons.add,
                  onTap: () {}),
            ],
          ),
          const SizedBox(height: 16),
          Panel(
            title: 'Requests',
            subtitle: 'Showing 1\u20135 of 41 requests',
            child: Column(
              children: [
                StaffTable(onOpen: () => widget.onNavigate('review')),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: const BoxDecoration(
                    border: Border(
                        top: BorderSide(
                            color: AppTokens.border)),
                  ),
                  child: Row(
                    mainAxisAlignment:
                        MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Showing 1\u20135 of 41 requests',
                          style: TextStyle(
                              fontSize: 10,
                              color: AppTokens.muted)),
                      Row(
                        children: [
                          for (final p in ['<', '1', '2', '3', '>'])
                            Container(
                              width: 29,
                              height: 29,
                              margin: const EdgeInsets.only(
                                  left: 4),
                              decoration: BoxDecoration(
                                color: p == '1'
                                    ? AppTokens.primary
                                    : const Color(0xFFF6F4F7),
                                borderRadius:
                                    BorderRadius.circular(10),
                              ),
                              alignment: Alignment.center,
                              child: Text(p,
                                  style: TextStyle(
                                      fontSize: 10,
                                      color: p == '1'
                                          ? Colors.white
                                          : AppTokens.muted)),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class StaffReviewPage extends StatefulWidget {
  const StaffReviewPage({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;
  @override
  State<StaffReviewPage> createState() => _StaffReviewPageState();
}

class _StaffReviewPageState extends State<StaffReviewPage> {
  String notice = '';
  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(38, 20, 38, 30),
          child: LayoutBuilder(
            builder: (context, c) {
              final wide = c.maxWidth > 900;
              final main = Column(
                children: [
                  Panel(
                    title: 'Request information',
                    subtitle:
                        'Submitted March 18, 2026 at 9:12 AM',
                    child: const Padding(
                      padding: EdgeInsets.all(20),
                      child: Wrap(
                        spacing: 40,
                        runSpacing: 22,
                        children: [
                          _Info('Purpose', 'Employment requirement'),
                          _Info('Document type', 'Barangay Clearance'),
                          _Info('Request type', 'Employment'),
                          _Info('Processing fee', 'To be confirmed'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Panel(
                    title: 'Attachments',
                    subtitle: '2 files uploaded by resident',
                    child: Column(
                      children: [
                        _file(Icons.image_outlined,
                            'valid-government-id.jpg', 'JPG \u00b7 1.8 MB', false),
                        _file(Icons.picture_as_pdf_outlined,
                            'proof-of-residency.pdf', 'PDF \u00b7 820 KB', true),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Panel(
                    title: 'Internal remarks',
                    subtitle: 'Only staff members can see these notes',
                    child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.end,
                        children: [
                          FlowField(
                              label: 'Add a note',
                              hint:
                                  'Write a note about this request...',
                              multiline: true),
                          SizedBox(height: 10),
                          FlowButton(
                              label: 'Save note',
                              secondary: true),
                        ],
                      ),
                    ),
                  ),
                ],
              );
              final side = Column(
                children: [
                  const Panel(
                    title: 'Resident',
                    subtitle: null,
                    child: Padding(
                      padding: EdgeInsets.all(17),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 20,
                                backgroundColor:
                                    Color(0xFFE3E0FF),
                                child: Text('MS',
                                    style: TextStyle(
                                        fontWeight:
                                            FontWeight.w800,
                                        color: AppTokens
                                            .primaryDark)),
                              ),
                              SizedBox(width: 12),
                              Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text('Maria Santos',
                                      style: TextStyle(
                                          fontSize: 12,
                                          fontWeight:
                                              FontWeight.w700)),
                                  Text('Resident since Jan 2024',
                                      style: TextStyle(
                                          fontSize: 9,
                                          color:
                                              AppTokens.muted)),
                                ],
                              ),
                            ],
                          ),
                          SizedBox(height: 8),
                          _Info('Email',
                              'maria.santos@example.com'),
                          _Info('Phone', '0917 123 4567'),
                          _Info('Address',
                              '18 Sampaguita St., Brgy. Mabini'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Panel(
                    title: 'Status history',
                    child: Padding(
                      padding: const EdgeInsets.all(17),
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: const [
                          _Hist(true, Icons.search,
                              'Under Review', 'Today \u00b7 10:24 AM',
                              'Started by Alex Rivera'),
                          _Hist(false, Icons.check,
                              'Submitted', 'Today \u00b7 9:12 AM', null),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: FlowButton(
                            label: 'Request correction',
                            icon: Icons.rate_review_outlined,
                            secondary: true,
                            onTap: () {}),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: FlowButton(
                            label: 'Reject request',
                            icon: Icons.block_outlined,
                            danger: true,
                            onTap: () {}),
                      ),
                    ],
                  ),
                ],
              );
              if (!wide) return Column(children: [main, const SizedBox(height: 16), side]);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 17, child: main),
                  const SizedBox(width: 18),
                  Expanded(flex: 7, child: side),
                ],
              );
            },
          ),
        ),
        if (notice.isNotEmpty)
          Positioned(
            top: 18,
            right: 24,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTokens.greenSoft,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.check_circle,
                      color: AppTokens.green, size: 18),
                  const SizedBox(width: 8),
                  Text(notice,
                      style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTokens.green)),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _file(IconData icon, String name, String meta, bool pdf) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: const BoxDecoration(
          border:
              Border(bottom: BorderSide(color: AppTokens.border)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: pdf ? AppTokens.redSoft : AppTokens.primarySoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon,
                  color: pdf ? AppTokens.red : AppTokens.primary,
                  size: 20),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: const TextStyle(
                          fontSize: 10, fontWeight: FontWeight.w700)),
                  Text(meta,
                      style: const TextStyle(
                          fontSize: 9, color: AppTokens.muted)),
                ],
              ),
            ),
            const FlowButton(
                label: 'View', icon: Icons.visibility_outlined, ghost: true),
          ],
        ),
      );
}

class _Info extends StatelessWidget {
  const _Info(this.small, this.strong);
  final String small;
  final String strong;
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(small,
              style:
                  const TextStyle(fontSize: 9, color: AppTokens.muted)),
          const SizedBox(height: 4),
          Text(strong,
              style: const TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _Hist extends StatelessWidget {
  const _Hist(this.current, this.icon, this.title, this.sub, this.note);
  final bool current;
  final IconData icon;
  final String title;
  final String sub;
  final String? note;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: current ? AppTokens.primary : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: AppTokens.primary, width: 2),
            ),
            child: Icon(icon,
                size: 14,
                color:
                    current ? Colors.white : AppTokens.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w700)),
                Text(sub,
                    style: const TextStyle(
                        fontSize: 9, color: AppTokens.muted)),
                if (note != null)
                  Text(note!,
                      style: const TextStyle(
                          fontSize: 10, color: AppTokens.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class StaffPlaceholder extends StatelessWidget {
  const StaffPlaceholder({super.key, required this.view});
  final String view;
  @override
  Widget build(BuildContext context) {
    const map = {
      'residents': ('Residents', 'Search resident profiles and view their request history.',
          Icons.groups_outlined, 'Resident directory'),
      'documents': ('Document Types', 'Manage requirements, fees, and processing information.',
          Icons.folder_open_outlined, 'Document catalog'),
      'reports': ('Reports', 'Monitor service volume and completion trends.',
          Icons.bar_chart_outlined, 'Monthly performance'),
    };
    final info = map[view] ??
        ('Workspace', 'Barangay service administration.', Icons.space_dashboard_outlined, 'Overview');
    return Center(
      child: Container(
        margin: const EdgeInsets.all(38),
        padding: const EdgeInsets.symmetric(vertical: 80, horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 70,
              height: 70,
              decoration: BoxDecoration(
                color: AppTokens.primarySoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(info.$3, size: 32, color: AppTokens.primary),
            ),
            const SizedBox(height: 16),
            Text(info.$4,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text(info.$2,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: AppTokens.muted)),
            const SizedBox(height: 18),
            FlowButton(label: 'Create new', icon: Icons.add, onTap: () {}),
          ],
        ),
      ),
    );
  }
}
