// Requirements + Form + Success — exact copy of prototype flows.
import 'package:flutter/material.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';
import '../../data/mock_data.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/common.dart';
import '../../widgets/phone_shell.dart';

class RequirementsScreen extends StatelessWidget {
  const RequirementsScreen({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MobileHeader(title: 'Requirements', back: true, onBack: () => onNavigate('home')),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: SoftRise(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 62,
                    height: 62,
                    decoration: BoxDecoration(
                      color: AppTokens.primarySoft,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(Icons.verified_user_outlined,
                        size: 32, color: AppTokens.primary),
                  ),
                  const SizedBox(height: 16),
                  const Eyebrow('Document request'),
                  const Text('Barangay Clearance',
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                  const Text('Official certification of your good standing within the barangay.',
                      style: TextStyle(fontSize: 13, color: AppTokens.muted)),
                  const SizedBox(height: 14),
                  _card([
                    const Text('Before you start',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    const Text('Have these ready to complete your request.',
                        style: TextStyle(fontSize: 12, color: AppTokens.muted)),
                    const SizedBox(height: 15),
                    for (final c in [
                      ('Valid government ID', 'Photo or scanned copy'),
                      ('Proof of residency', 'Utility bill or barangay ID'),
                      ('Purpose of request', 'A short description is enough'),
                    ])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 15),
                        child: Row(
                          children: [
                            const Icon(Icons.check_circle, color: AppTokens.green),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.$1,
                                    style: const TextStyle(
                                        fontSize: 13, fontWeight: FontWeight.w700)),
                                Text(c.$2,
                                    style: const TextStyle(
                                        fontSize: 11, color: AppTokens.muted)),
                              ],
                            ),
                          ],
                        ),
                      ),
                  ]),
                  Row(
                    children: [
                      Expanded(
                        child: _info(Icons.payments_outlined, 'Fee', 'To be confirmed'),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _info(Icons.schedule_outlined, 'Processing', '2\u20133 business days'),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTokens.primarySoft,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline, color: AppTokens.primaryDark, size: 20),
                        SizedBox(width: 9),
                        Expanded(
                          child: Text(
                              'You\u2019ll receive a notification when your document is ready. Bring your original ID at pickup.',
                              style: TextStyle(fontSize: 11, color: AppTokens.primaryDark)),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 80),
                ],
              ),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 17),
          color: Colors.white,
          child: FlowButton(
            label: 'Start request',
            icon: Icons.arrow_forward,
            full: true,
            onTap: () => onNavigate('form'),
          ),
        ),
      ],
    );
  }

  Widget _card(List<Widget> kids) => Container(
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.only(bottom: 12),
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
            crossAxisAlignment: CrossAxisAlignment.start, children: kids),
      );

  Widget _info(IconData icon, String small, String strong) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(17),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppTokens.primary),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(small,
                    style:
                        const TextStyle(fontSize: 10, color: AppTokens.muted)),
                Text(strong, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
      );
}

class RequestFormScreen extends StatefulWidget {
  const RequestFormScreen({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;
  @override
  State<RequestFormScreen> createState() => _RequestFormScreenState();
}

class _RequestFormScreenState extends State<RequestFormScreen> {
  final controller = PageController();
  int step = 0;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MobileHeader(
            title: 'New Request',
            back: true,
            onBack: () => widget.onNavigate('requirements')),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SmoothPageIndicator(
                  controller: controller,
                  count: 3,
                  effect: WormEffect(
                    dotWidth: 40,
                    dotHeight: 4,
                    activeDotColor: AppTokens.primary,
                    dotColor: const Color(0xFFDBE1E8),
                    radius: 10,
                    spacing: 5,
                  ),
                ),
                const SizedBox(height: 22),
                const Eyebrow('Barangay Clearance'),
                const Text('Request details',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                const Text('Tell us what the document will be used for.',
                    style: TextStyle(fontSize: 13, color: AppTokens.muted)),
                const SizedBox(height: 20),
                const FlowField(
                    label: 'Purpose of request',
                    hint: 'e.g. Employment requirement',
                    multiline: true),
                const SizedBox(height: 17),
                const Text('Request type',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF344255))),
                const SizedBox(height: 7),
                DropdownButtonFormField<String>(
                  initialValue: null,
                  hint: const Text('Select a request type',
                      style: TextStyle(fontSize: 13)),
                  items: const ['Employment', 'Business permit', 'Personal records']
                      .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (_) {},
                ),
                const SizedBox(height: 17),
                const Text('Supporting documents',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF344255))),
                const SizedBox(height: 7),
                Container(
                  height: 115,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAF9FF),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: const Color(0xFFCBC6EF), style: BorderStyle.solid),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircleAvatar(
                        backgroundColor: AppTokens.primarySoft,
                        child: Icon(Icons.upload_file, color: AppTokens.primary),
                      ),
                      SizedBox(height: 5),
                      Text('Tap to upload files',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      Text('JPG, PNG or PDF \u00b7 Max 5 MB',
                          style: TextStyle(fontSize: 10, color: AppTokens.muted)),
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
                      Icon(Icons.lock, size: 16, color: AppTokens.primaryDark),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                            'Your information is securely handled by authorized barangay staff.',
                            style: TextStyle(fontSize: 10, color: AppTokens.primaryDark)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 17),
          color: Colors.white,
          child: Row(
            children: [
              Expanded(
                child: FlowButton(
                  label: 'Back',
                  secondary: true,
                  onTap: () => widget.onNavigate('requirements'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FlowButton(
                  label: 'Review & submit',
                  onTap: () => widget.onNavigate('success'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class SuccessScreen extends StatelessWidget {
  const SuccessScreen({super.key, required this.onNavigate});
  final ValueChanged<String> onNavigate;
  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(26, 70, 26, 24),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppTokens.greenSoft,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 7),
            ),
            child: const Icon(Icons.check, color: AppTokens.green, size: 40),
          ),
          const SizedBox(height: 17),
          const Eyebrow('Request submitted'),
          const Text('You\u2019re all set!',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          const Text(
              'Your request was sent to the barangay office for review. We\u2019ll notify you when its status changes.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppTokens.muted)),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: const Color(0xFFF0EEFF),
              borderRadius: BorderRadius.circular(17),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Reference number',
                          style: TextStyle(fontSize: 10, color: AppTokens.muted)),
                      Text(MockData.ref,
                          style: TextStyle(
                              color: AppTokens.primaryDark,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6)),
                    ],
                  ),
                ),
                IconButton(
                    onPressed: () {},
                    icon: const Icon(Icons.content_copy,
                        size: 18, color: AppTokens.primary)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Align(
            alignment: Alignment.centerLeft,
            child: Text('What happens next?',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: 12),
          for (final s in [
            ('Staff review', 'Your details and attachments are checked'),
            ('Processing', 'The document is prepared and approved'),
            ('Pickup', 'You\u2019ll be notified when it\u2019s ready'),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 11),
              child: Row(
                children: [
                  Container(
                    width: 25,
                    height: 25,
                    decoration: const BoxDecoration(
                      color: AppTokens.primarySoft,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Text('${[
                      'Staff review',
                      'Processing',
                      'Pickup'
                    ].indexOf(s.$1) + 1}',
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: AppTokens.primary)),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(s.$1,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w700)),
                      Text(s.$2,
                          style: const TextStyle(
                              fontSize: 10, color: AppTokens.muted)),
                    ],
                  ),
                ],
              ),
            ),
          FlowButton(
              label: 'Track my request',
              full: true,
              onTap: () => onNavigate('detail')),
          const SizedBox(height: 6),
          FlowButton(
              label: 'Back to home',
              ghost: true,
              full: true,
              onTap: () => onNavigate('home')),
        ],
      ),
    );
  }
}
