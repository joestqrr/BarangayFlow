// Requirements + Form + Success, backed by the live API.
// Form supports one optional attachment (JPG/PNG/PDF, 5 MB client check).
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:smooth_page_indicator/smooth_page_indicator.dart';

import '../../api/api_client.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/phone_shell.dart';
import 'resident_app.dart';

class RequirementsScreen extends StatefulWidget {
  const RequirementsScreen({
    super.key,
    required this.api,
    required this.docId,
    required this.onNavigate,
  });
  final ApiClient api;
  final int docId;
  final ResidentNav onNavigate;

  @override
  State<RequirementsScreen> createState() => _RequirementsScreenState();
}

class _RequirementsScreenState extends State<RequirementsScreen> {
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, dynamic>> _load() async {
    final res = await widget.api.get('/api/document-types/${widget.docId}');
    return Map<String, dynamic>.from(res['data'] as Map);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MobileHeader(
            title: 'Requirements',
            back: true,
            onBack: () => widget.onNavigate('home')),
        Expanded(
          child: FutureBuilder<Map<String, dynamic>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError || !snap.hasData) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: LoadError(
                    message: 'Could not load requirements.',
                    onRetry: () => setState(() => _future = _load()),
                  ),
                );
              }
              return _content(snap.data!);
            },
          ),
        ),
      ],
    );
  }

  Widget _content(Map<String, dynamic> doc) {
    final reqs = List<Map<String, dynamic>>.from(doc['requirements'] as List? ?? []);
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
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
                Text('${doc['name']}',
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w800)),
                Text('${doc['description'] ?? ''}',
                    style: const TextStyle(
                        fontSize: 13, color: AppTokens.muted)),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(16),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color:
                            AppTokens.primaryDark.withValues(alpha: 0.07),
                        blurRadius: 26,
                        offset: const Offset(0, 9),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Before you start',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800)),
                      const Text(
                          'Have these ready to complete your request.',
                          style: TextStyle(
                              fontSize: 12, color: AppTokens.muted)),
                      const SizedBox(height: 15),
                      for (final r in reqs)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 15),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle,
                                  color: AppTokens.green),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text('${r['label']}',
                                        style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700)),
                                    if ((r['detail'] ?? '') != '')
                                      Text('${r['detail']}',
                                          style: const TextStyle(
                                              fontSize: 11,
                                              color: AppTokens.muted)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: _info(Icons.payments_outlined, 'Fee',
                          '${doc['fee_note'] ?? 'To be confirmed'}'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _info(Icons.schedule_outlined, 'Processing',
                          '${doc['processing_time_note'] ?? ''}'),
                    ),
                  ],
                ),
                if ((doc['pickup_note'] ?? '') != '')
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTokens.primarySoft,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline,
                            color: AppTokens.primaryDark, size: 20),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text('${doc['pickup_note']}',
                              style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTokens.primaryDark)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 17),
            color: Colors.white,
            child: FlowButton(
              label: 'Start request',
              icon: Icons.arrow_forward,
              full: true,
              onTap: () =>
                  widget.onNavigate('form', docId: widget.docId),
            ),
          ),
        ),
      ],
    );
  }

  Widget _info(IconData icon, String small, String strong) => Container(
        padding: const EdgeInsets.all(12),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(17),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppTokens.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(small,
                      style: const TextStyle(
                          fontSize: 10, color: AppTokens.muted)),
                  Text(strong,
                      style: const TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ],
        ),
      );
}

class RequestFormScreen extends StatefulWidget {
  const RequestFormScreen({
    super.key,
    required this.api,
    required this.docId,
    required this.onNavigate,
  });
  final ApiClient api;
  final int docId;
  final ResidentNav onNavigate;

  @override
  State<RequestFormScreen> createState() => _RequestFormScreenState();
}

class _RequestFormScreenState extends State<RequestFormScreen> {
  final controller = PageController();
  final purpose = TextEditingController();
  String? requestType;
  PlatformFile? picked;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    controller.dispose();
    purpose.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
      withData: kIsWeb,
    );
    if (res != null && res.files.isNotEmpty) {
      final file = res.files.single;
      if ((file.size) > 5 * 1024 * 1024) {
        setState(() => error = 'File exceeds the 5 MB limit.');
        return;
      }
      setState(() {
        picked = file;
        error = null;
      });
    }
  }

  Future<void> _submit() async {
    if (purpose.text.trim().isEmpty) {
      setState(() => error = 'Please tell us what the document is for.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final res = await widget.api.post('/api/requests', {
        'document_type_id': widget.docId,
        'purpose': purpose.text.trim(),
        if (requestType != null) 'request_type': requestType,
      });
      final data = Map<String, dynamic>.from(res['data'] as Map);
      final int id = data['id'] as int;
      if (picked != null) {
        try {
          if (picked!.bytes != null) {
            await widget.api.uploadBytes(
              '/api/requests/$id/attachments',
              picked!.bytes!,
              picked!.name,
              'file',
            );
          } else if (picked!.path != null) {
            await widget.api.upload(
              '/api/requests/$id/attachments',
              picked!.path!,
              'file',
            );
          }
        } on ApiException catch (e) {
          if (mounted) {
            setState(() => error =
                'Request sent, but the file failed: ${e.message}');
          }
          widget.onNavigate('success',
              requestId: id, refNo: data['reference_number'] as String);
          return;
        }
      }
      widget.onNavigate('success',
          requestId: id, refNo: data['reference_number'] as String);
    } on ApiException catch (e) {
      setState(() => error = e.message);
    } catch (_) {
      setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        MobileHeader(
            title: 'New Request',
            back: true,
            onBack: () =>
                widget.onNavigate('requirements', docId: widget.docId)),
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
                const Text('Request details',
                    style:
                        TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                const Text('Tell us what the document will be used for.',
                    style:
                        TextStyle(fontSize: 13, color: AppTokens.muted)),
                const SizedBox(height: 20),
                const Text('Purpose of request',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF344255))),
                const SizedBox(height: 7),
                TextField(
                  controller: purpose,
                  maxLines: 4,
                  decoration: const InputDecoration(
                      hintText: 'e.g. Employment requirement'),
                ),
                const SizedBox(height: 17),
                const Text('Request type (optional)',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF344255))),
                const SizedBox(height: 7),
                DropdownButtonFormField<String>(
                  initialValue: requestType,
                  hint: const Text('Select a request type',
                      style: TextStyle(fontSize: 13)),
                  items: const [
                    'Employment',
                    'Business permit',
                    'Personal records'
                  ]
                      .map((e) =>
                          DropdownMenuItem(value: e, child: Text(e)))
                      .toList(),
                  onChanged: (v) => setState(() => requestType = v),
                ),
                const SizedBox(height: 17),
                const Text('Supporting documents (optional)',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF344255))),
                const SizedBox(height: 7),
                GestureDetector(
                  onTap: _pickFile,
                  child: Container(
                    height: 115,
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAF9FF),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFFCBC6EF)),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CircleAvatar(
                          backgroundColor: AppTokens.primarySoft,
                          child: Icon(Icons.upload_file,
                              color: AppTokens.primary),
                        ),
                        const SizedBox(height: 5),
                        Text(
                            picked == null
                                ? 'Tap to upload a file'
                                : picked!.name,
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700)),
                        const Text('JPG, PNG or PDF \u00b7 Max 5 MB',
                            style: TextStyle(
                                fontSize: 10, color: AppTokens.muted)),
                      ],
                    ),
                  ),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTokens.redSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(error!,
                        style: const TextStyle(
                            fontSize: 12, color: AppTokens.red)),
                  ),
                ],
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
                  onTap: () => widget.onNavigate('requirements',
                      docId: widget.docId),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: busy
                    ? const Center(child: CircularProgressIndicator())
                    : FlowButton(
                        label: 'Review & submit', onTap: _submit),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class SuccessScreen extends StatelessWidget {
  const SuccessScreen(
      {super.key, required this.refNo, required this.onNavigate});
  final String refNo;
  final ResidentNav onNavigate;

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
            child:
                const Icon(Icons.check, color: AppTokens.green, size: 40),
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
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Reference number',
                          style: TextStyle(
                              fontSize: 10, color: AppTokens.muted)),
                      Text(refNo,
                          style: const TextStyle(
                              color: AppTokens.primaryDark,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          FlowButton(
              label: 'Track my request',
              full: true,
              onTap: () => onNavigate('requests')),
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
