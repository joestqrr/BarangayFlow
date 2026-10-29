// Requirements + Form + Success — live API, exact Figma v2 styling.
import 'dart:ui';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../api/api_client.dart';
import '../../api/fetch_cache.dart';
import '../../api/offline_cache.dart';
import '../../offline/offline_sync.dart';
import '../../offline/request_draft.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/figma_motion.dart';
import '../../widgets/phone_shell.dart';
import 'resident_app.dart';

// ── Requirements ──────────────────────────────────────────
class RequirementsScreen extends StatefulWidget {
  const RequirementsScreen({super.key, required this.api, required this.docId, required this.onNavigate});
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
    try {
      final res = await fetchPersisted(
          '/api/document-types/${widget.docId}',
          () => widget.api.get('/api/document-types/${widget.docId}'));
      return Map<String, dynamic>.from(res['data'] as Map);
    } catch (_) {
      // Offline and this document's detail was never opened: the cached
      // catalog still has its name/description/notes, and the screen's
      // built-in checklist covers the requirements.
      final cached = await cachedDocumentType(widget.docId);
      if (cached != null) return cached;
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        FloatingBackHeader(onBack: () => widget.onNavigate('home')),
        Expanded(
          child: FutureBuilder<Map<String, dynamic>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(18, 12, 18, 32),
                  child: Column(
                    children: [
                      ShimmerCard(height: 120, radius: 20),
                      SizedBox(height: 12),
                      ShimmerCard(height: 180, radius: 20),
                    ],
                  ),
                );
              }
              if (snap.hasError || !snap.hasData) {
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: LoadError(
                    message: 'Could not load requirements.',
                    onRetry: () => setState(() {
                      _future = _load();
                    }),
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
    final c = AppColors.of(context);
    final reqs = List<Map<String, dynamic>>.from(doc['requirements'] as List? ?? []);
    return Stack(
      children: [
        SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 110),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // document-hero
              SoftRise(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 66,
                        height: 66,
                        margin: const EdgeInsets.only(bottom: 17),
                        decoration: BoxDecoration(
                          color: c.primarySoft,
                          borderRadius: BorderRadius.circular(22),
                          boxShadow: [
                            BoxShadow(
                              color: c.primary.withValues(alpha: 0.55),
                              blurRadius: 24,
                              offset: Offset(0, 12),
                              spreadRadius: -14,
                            ),
                          ],
                        ),
                        child: Icon(Icons.verified_user_outlined, size: 34, color: c.primary),
                      ),
                      const Eyebrow('Document request'),
                      const SizedBox(height: 5),
                      Text('${doc['name']}',
                          style: const TextStyle(
                              fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -1.0, height: 1.2)),
                      const SizedBox(height: 7),
                      Text('${doc['description'] ?? ''}',
                          style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted, height: 1.65)),
                    ],
                  ),
                ),
              ),
              // content-card
              SoftRise(
                delay: 80.ms,
                child: Container(
                  padding: const EdgeInsets.all(17),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    border: Border.all(color: c.borderSoft),
                    boxShadow: AppTokens.shadowSm,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Before you start',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.32)),
                      const SizedBox(height: 4),
                      Text('Have these ready to complete your request.',
                          style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
                      const SizedBox(height: 16),
                      for (final r in reqs.isEmpty
                          ? [
                              {'label': 'Valid government ID', 'detail': 'Photo or scanned copy'},
                              {'label': 'Proof of residency', 'detail': 'Utility bill or barangay ID'},
                              {'label': 'Purpose of request', 'detail': 'A short description is enough'},
                            ]
                          : reqs)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.check_circle_outline, color: c.green, size: 22),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('${r['label']}',
                                        style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                                    if ((r['detail'] ?? '') != '')
                                      Text('${r['detail']}',
                                          style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              // info-grid
              SoftRise(
                delay: 140.ms,
                child: Row(
                  children: [
                    Expanded(child: _info(Icons.payments_outlined, 'Fee', '${doc['fee_note'] ?? 'To be confirmed'}')),
                    const SizedBox(width: 10),
                    Expanded(
                        child:
                            _info(Icons.schedule_outlined, 'Processing', '${doc['processing_time_note'] ?? '2–3 business days'}')),
                  ],
                ),
              ),
              // pickup-note
              SoftRise(
                delay: 180.ms,
                child: Container(
                  padding: const EdgeInsets.all(13),
                  margin: const EdgeInsets.only(top: 0, bottom: 8),
                  decoration: BoxDecoration(
                    color: c.primarySoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, color: c.primaryDark, size: 20),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(
                          (doc['pickup_note'] as String?)?.isNotEmpty == true
                              ? '${doc['pickup_note']}'
                              : 'You’ll receive a notification when your document is ready. Bring your original ID at pickup.',
                          style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted, height: 1.6),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        // sticky-action
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                key: const ValueKey('sticky-action'),
                padding: EdgeInsets.fromLTRB(18, 12, 18, 17),
                // navTint is the theme-aware blurred-bar tint (white-ish in
                // light, deep surface in dark). onBrand is white in both
                // modes, which left a white slab under the buttons in dark.
                color: c.navTint,
                child: FlowButton(
                  label: 'Start request',
                  trailingIcon: Icons.arrow_forward,
                  full: true,
                  onTap: () => widget.onNavigate('form', docId: widget.docId),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _info(IconData icon, String small, String strong) {
    final c = AppColors.of(context);
    return Container(
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          boxShadow: AppTokens.shadowSm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: c.primary, size: 22),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(small, style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
                  const SizedBox(height: 3),
                  Text(strong, style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          ],
        ),
      );
  }
}

// ── Request form ──────────────────────────────────────────
class RequestFormScreen extends StatefulWidget {
  const RequestFormScreen({
    super.key,
    required this.api,
    required this.docId,
    required this.onNavigate,
    required this.sync,
  });
  final ApiClient api;
  final int docId;
  final ResidentNav onNavigate;
  final OfflineSync sync;

  @override
  State<RequestFormScreen> createState() => _RequestFormScreenState();
}

class _RequestFormScreenState extends State<RequestFormScreen> {
  final purpose = TextEditingController();
  String? requestType;
  PlatformFile? picked;
  bool busy = false;
  String? error;
  bool _dragHover = false;
  int step = 0;

  /// Name of the document being requested. Loaded from the same cached
  /// document-type the Requirements screen fetched, so the form header and
  /// review never hardcode a type the resident didn't pick.
  String docName = '';

  @override
  void initState() {
    super.initState();
    _loadDocName();
  }

  Future<void> _loadDocName() async {
    try {
      final res = await fetchPersisted(
          '/api/document-types/${widget.docId}',
          () => widget.api.get('/api/document-types/${widget.docId}'));
      final name = '${(res['data'] as Map)['name'] ?? ''}'.trim();
      if (mounted && name.isNotEmpty) setState(() => docName = name);
    } catch (_) {
      // Offline: fall back to the cached catalog, then to the neutral label.
      final cached = await cachedDocumentType(widget.docId);
      final name = '${cached?['name'] ?? ''}'.trim();
      if (mounted && name.isNotEmpty) setState(() => docName = name);
    }
  }

  @override
  void dispose() {
    purpose.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
    );
    if (file == null) return;
    final len = await file.length() ?? file.lengthSync() ?? 0;
    if (len > 5 * 1024 * 1024) {
      setState(() => error = 'File exceeds the 5 MB limit.');
      return;
    }
    setState(() {
      picked = file;
      error = null;
    });
  }

  void _goToReview() {
    if (purpose.text.trim().isEmpty) {
      setState(() => error = 'Please tell us what the document is for.');
      return;
    }
    setState(() {
      error = null;
      step = 1;
    });
  }

  Future<void> _submit() async {
    if (step != 1) return;
    if (purpose.text.trim().isEmpty) {
      setState(() {
        step = 0;
        error = 'Please tell us what the document is for.';
      });
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      // Online: create the request and return its data. Offline: park it in
      // the outbox under a DRAFT- reference that syncs when the API is back.
      final outcome = await widget.sync.submit(
        docId: widget.docId,
        docName: docName,
        purpose: purpose.text.trim(),
        requestType: requestType,
      );
      // New request (or a draft about to become one), so cached lists are stale.
      invalidateApiCache('/api/requests');

      if (outcome.isQueued) {
        final draft = outcome.draft!;
        if (picked != null && mounted) {
          // Files are not queued offline: the attachment endpoint needs a
          // server-side request id that does not exist yet.
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Saved offline. Add “${picked!.name}” from the request after it is submitted.'),
            duration: const Duration(seconds: 6),
          ));
        }
        widget.onNavigate('queued', refNo: draft.localRef, draftId: draft.id);
        return;
      }

      final data = outcome.request!;
      final int id = data['id'] as int;
      if (picked != null) {
        try {
          if (picked!.path != null && !kIsWeb) {
            await widget.api.upload(
              '/api/requests/$id/attachments',
              picked!.path!,
              'file',
            );
          } else {
            final bytes = await picked!.readAsBytes();
            await widget.api.uploadBytes(
              '/api/requests/$id/attachments',
              bytes,
              picked!.name,
              'file',
            );
          }
        } on ApiException catch (e) {
          // Request was created; only the file failed. The form is about to
          // be replaced by the Success screen, so a setState error here would
          // never render — surface it as a SnackBar instead and let the
          // resident attach the file from the request page.
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
              content: Text(
                  'Request created, but the file failed: ${e.message}. '
                  'Open the request to add it.'),
              duration: const Duration(seconds: 6),
            ));
          }
          widget.onNavigate('success',
              requestId: id, refNo: data['reference_number'] as String);
          return;
        }
      }
      widget.onNavigate('success', requestId: id, refNo: data['reference_number'] as String);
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
    final c = AppColors.of(context);
    return Column(
      children: [
        FloatingBackHeader(
            onBack: () => step == 1
                ? setState(() => step = 0)
                : widget.onNavigate('requirements', docId: widget.docId)),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StepLine(active: step, count: 2),
                const SizedBox(height: 23),
                SoftRise(
                  key: ValueKey('step-$step-heading'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Eyebrow(docName.isEmpty ? 'Document request' : docName),
                      const SizedBox(height: 5),
                      Text(step == 0 ? 'Request details' : 'Review & Submit',
                          style: const TextStyle(
                              fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -1.0)),
                      const SizedBox(height: 5),
                      Text(
                          step == 0
                              ? 'Tell us what the document will be used for.'
                              : 'Check everything looks right before you send it.',
                          style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted)),
                    ],
                  ),
                ),
                if (step == 0) ...[
                const SizedBox(height: 20),
                SoftRise(
                  delay: 80.ms,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Purpose of request',
                          style: TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.inkSoft)),
                      const SizedBox(height: 7),
                      TextField(
                        controller: purpose,
                        maxLines: 4,
                        style: const TextStyle(fontSize: AppTokens.fsSmall),
                        decoration: const InputDecoration(hintText: 'e.g. Employment requirement'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 17),
                SoftRise(
                  delay: 120.ms,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Request type',
                          style: TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.inkSoft)),
                      const SizedBox(height: 7),
                      DropdownButtonFormField<String>(
                        initialValue: requestType,
                        hint: Text('Select a request type', style: TextStyle(fontSize: AppTokens.fsSmall)),
                        style: TextStyle(fontSize: AppTokens.fsSmall, color: c.ink),
                        items: const ['Employment', 'Business permit', 'Personal records']
                            .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                            .toList(),
                        onChanged: (v) => setState(() => requestType = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 17),
                SoftRise(
                  delay: 160.ms,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Supporting documents',
                          style: TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.inkSoft)),
                      const SizedBox(height: 7),
                      MouseRegion(
                        onEnter: (_) => setState(() => _dragHover = true),
                        onExit: (_) => setState(() => _dragHover = false),
                        child: GestureDetector(
                          onTap: _pickFile,
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            curve: AppTokens.ease,
                            constraints: const BoxConstraints(minHeight: 120),
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            // Color/border change only — no shift (flickers).
                            decoration: BoxDecoration(
                              color: _dragHover ? c.primarySoft : c.uploadBg,
                              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                              border: Border.all(
                                color: _dragHover ? c.primary : c.uploadBorder,
                                width: 1.5,
                                style: BorderStyle.solid,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: c.surface,
                                    borderRadius: BorderRadius.circular(14),
                                    boxShadow: AppTokens.shadowSm,
                                  ),
                                  child: Icon(
                                    picked == null ? Icons.upload_file : Icons.check_circle,
                                    color: picked == null ? c.primary : c.green,
                                    size: 22,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(picked == null ? 'Tap to upload files' : picked!.name,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                                Text('JPG, PNG or PDF · Max 5 MB',
                                    style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: EdgeInsets.all(13),
                  decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(16)),
                  child: Row(
                    children: [
                      Icon(Icons.lock, size: 16, color: c.primaryDark),
                      SizedBox(width: 9),
                      Expanded(
                        child: Text('Your information is securely handled by authorized barangay staff.',
                            style: TextStyle(fontSize: AppTokens.fsMeta, color: c.primaryDark, height: 1.5)),
                      ),
                    ],
                  ),
                ),
                ], // ── end step 0 fields ──
                if (step == 1) ...[
                  const SizedBox(height: 20),
                  SoftRise(
                    key: const ValueKey('step-1-review'),
                    child: _reviewCard(),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: EdgeInsets.all(13),
                    decoration: BoxDecoration(color: c.primarySoft, borderRadius: BorderRadius.circular(16)),
                    child: Row(
                      children: [
                        Icon(Icons.lock, size: 16, color: c.primaryDark),
                        SizedBox(width: 9),
                        Expanded(
                          child: Text('Your information is securely handled by authorized barangay staff.',
                              style: TextStyle(fontSize: AppTokens.fsMeta, color: c.primaryDark, height: 1.5)),
                        ),
                      ],
                    ),
                  ),
                ],
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(color: c.redSoft, borderRadius: BorderRadius.circular(12)),
                    child: Text(error!, style: TextStyle(fontSize: AppTokens.fsSmall, color: c.red)),
                  ).animate().shake(duration: 350.ms).fadeIn(duration: 250.ms),
                ],
              ],
            ),
          ),
        ),
        ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
            child: Container(
              key: const ValueKey('sticky-action'),
              padding: EdgeInsets.fromLTRB(18, 12, 18, 17),
              // Same theme-aware bar tint as the requirements footer.
              color: c.navTint,
              child: Row(
                children: [
                  Expanded(
                    child: FlowButton(
                      label: step == 1 ? 'Edit details' : 'Back',
                      secondary: true,
                      onTap: () => step == 1
                          ? setState(() => step = 0)
                          : widget.onNavigate('requirements', docId: widget.docId),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: busy
                        ? const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5)))
                        : step == 0
                            ? FlowButton(label: 'Review Request', onTap: _goToReview)
                            : FlowButton(label: 'Submit Request', onTap: _submit),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Step 2 summary — every row can be edited without losing input.
  Widget _reviewCard() {
    final c = AppColors.of(context);
    final purposeText =
        purpose.text.trim().isEmpty ? '—' : purpose.text.trim();
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: c.borderSoft),
        boxShadow: AppTokens.shadowSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Your request',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.32)),
              GestureDetector(
                onTap: () => setState(() => step = 0),
                // Inline "Edit" is a pressable — 44px hit area, opaque so
                // the whole padded box responds, not just the glyphs.
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 13),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.edit_outlined, size: 16, color: c.primary),
                      SizedBox(width: 4),
                      Text('Edit',
                          style: TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.primary)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('Confirm the details below, then submit.',
              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
          const SizedBox(height: 14),
          _reviewRow(
            icon: Icons.description_outlined,
            label: 'Document',
            value: docName.isEmpty ? '—' : docName,
            placeholder: docName.isEmpty,
          ),
          // No per-row Edit here: Purpose and Request type both live on the
          // same form step, so an inline link could only repeat the
          // step-0 jump the header "Edit" and the footer "Edit details"
          // already offer — three doors to the same room.
          _reviewRow(
            icon: Icons.notes_outlined,
            label: 'Purpose of request',
            value: purposeText,
            placeholder: purpose.text.trim().isEmpty,
          ),
          _reviewRow(
            icon: Icons.category_outlined,
            label: 'Request type',
            value: requestType ?? 'Not specified',
            placeholder: requestType == null,
          ),
          _reviewRow(
            icon: picked == null ? Icons.upload_file : Icons.check_circle,
            iconColor: picked == null ? c.primary : c.green,
            label: 'Supporting document',
            value: picked?.name ?? 'None attached',
            // The file row KEEPS its inline actions: attaching a file here
            // is real work done in place, not a jump the header/footer
            // buttons could do for the resident.
            placeholder: picked == null,
            actionLabel: picked == null ? 'Add' : 'Change',
            onAction: () async {
              await _pickFile();
            },
            onClear: picked == null
                ? null
                : () => setState(() {
                      picked = null;
                    }),
          ),
        ],
      ),
    );
  }

  Widget _reviewRow({
    required IconData icon,
    required String label,
    required String value,
    Color? iconColor,
    bool placeholder = false,
    String? actionLabel,
    VoidCallback? onAction,
    VoidCallback? onClear,
  }) {
    // A const default can't read the palette, so "brand" is resolved here.
    final c = AppColors.of(context);
    final iconTint = iconColor ?? c.primary;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.primarySoft,
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: iconTint, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
                const SizedBox(height: 3),
                // Filled fields read bold + ink; placeholders ('—', 'Not
                // specified', 'None attached') read muted + regular so a
                // quick scan separates what the resident provided from
                // what is still empty.
                Text(value,
                    style: TextStyle(
                        fontSize: AppTokens.fsSmall,
                        fontWeight: placeholder ? FontWeight.w500 : FontWeight.w700,
                        color: placeholder ? c.muted : c.ink)),
                if (onAction != null || onClear != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        if (onAction != null)
                          GestureDetector(
                            onTap: onAction,
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 12),
                              child: Text(actionLabel ?? 'Edit',
                                  style: TextStyle(
                                      fontSize: AppTokens.fsSmall,
                                      fontWeight: FontWeight.w700,
                                      color: c.primary)),
                            ),
                          ),
                        if (onAction != null && onClear != null) ...[
                          Text('  ·  ', style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
                        ],
                        if (onClear != null)
                          GestureDetector(
                            onTap: onClear,
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                  horizontal: 4, vertical: 12),
                              child: Text('Remove',
                                  style: TextStyle(
                                      fontSize: AppTokens.fsSmall,
                                      fontWeight: FontWeight.w700,
                                      color: c.red)),
                            ),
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

// ── Success ───────────────────────────────────────────────
class SuccessScreen extends StatelessWidget {
  const SuccessScreen({
    super.key,
    required this.refNo,
    required this.onNavigate,
    this.requestId,
    this.queued = false,
    this.sync,
    this.draftId,
  });
  final String refNo;
  final ResidentNav onNavigate;
  final int? requestId;

  /// True when the request never reached the server and is waiting in the
  /// offline outbox. The copy must not claim it was submitted.
  final bool queued;

  /// The outbox + draft behind a queued submission. When present the screen
  /// follows [sync], so the copy flips from "Saved for later" to "You're all
  /// set" the moment a background retry succeeds — without leaving the page.
  final OfflineSync? sync;
  final String? draftId;

  Future<void> _retry(BuildContext context) async {
    final id = draftId;
    if (id == null) return;
    await sync!.retryDraft(id);
    if (!context.mounted) return;
    final still = sync!.draftById(id);
    // A successful retry rebuilds this screen through [sync]; only a draft
    // still sitting on the device needs a message.
    if (still == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content:
          Text(still.error ?? 'Still offline. We’ll keep trying in the background.'),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final outbox = sync;
    if (outbox == null) return _body(context);
    return AnimatedBuilder(
      animation: outbox,
      builder: (context, _) => _body(context),
    );
  }

  Widget _body(BuildContext context) {
    final c = AppColors.of(context);
    final outbox = sync;
    final id = draftId;
    final draft =
        queued && outbox != null && id != null ? outbox.draftById(id) : null;
    // Once the draft leaves the outbox this session, the outbox holds the real
    // server request it became — the only honest source for a BF- reference.
    final synced = queued && draft == null && outbox != null && id != null
        ? outbox.syncedRequestFor(id)
        : null;
    final waiting = queued && draft != null;
    final failed = draft?.state == DraftState.failed;
    final trackId =
        synced?['id'] is num ? (synced!['id'] as num).toInt() : requestId;
    final shownRef = !queued
        ? refNo
        : waiting
            ? refNo
            : '${synced?['reference_number'] ?? ''}';

    final eyebrow = failed
        ? 'Still on this device'
        : waiting
            ? 'Saved on this device'
            : 'Request submitted';
    final headline = failed
        ? 'Not sent yet'
        : waiting
            ? 'Saved for later!'
            : 'You’re all set!';
    final copy = failed
        ? '${draft?.error ?? 'The barangay server did not accept this request.'} '
            'Your draft is safe in My Requests — you can try again or delete it.'
        : waiting
            ? 'Your request is saved on this device. It will be sent automatically once the barangay server is reachable — there’s nothing else to do.'
            : queued
                ? 'Your saved request reached the barangay office as soon as the server was back. We’ll notify you when its status changes.'
                : 'Your request was sent to the barangay office for review. We’ll notify you when its status changes.';

    return Container(
      key: const ValueKey('success-halo'),
      decoration: BoxDecoration(
        // Fade into the page background, never into `onBrand`: onBrand is
        // white in both modes, so the old dark-mode gradient washed the whole
        // screen white and buried the muted copy in it.
        gradient: RadialGradient(
          center: const Alignment(0, -0.68),
          radius: 0.9,
          colors: [c.successHalo, c.canvas],
          stops: const [0.0, 0.66],
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(26, 72, 26, 24),
        child: Column(
          children: [
            const SuccessCheck(),
            const SizedBox(height: 20),
            Eyebrow(eyebrow),
            const SizedBox(height: 6),
            Text(headline,
                style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -1.0)),
            const SizedBox(height: 8),
            Text(
              copy,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted, height: 1.65),
            ),
            const SizedBox(height: 22),
            // reference-card
            if (shownRef.isNotEmpty)
              SoftRise(
                delay: 150.ms,
                child: Container(
                  padding: const EdgeInsets.all(15),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: c.primarySoft,
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(waiting ? 'Draft reference' : 'Reference number',
                                style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
                            Text(shownRef,
                                style: TextStyle(
                                    color: c.primaryDark,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                    fontSize: 14)),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: shownRef));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Reference number copied')),
                          );
                        },
                        // Copy glyph alone is 18px — pad to a 44px target.
                        behavior: HitTestBehavior.opaque,
                        child: Semantics(
                          button: true,
                          label: 'Copy reference number',
                          child: Padding(
                            padding: EdgeInsets.all(13),
                            child: Icon(Icons.content_copy,
                                size: 18, color: c.primary),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            // next-steps
            SoftRise(
              delay: 220.ms,
              child: Container(
                margin: const EdgeInsets.only(bottom: 18),
                padding: const EdgeInsets.all(17),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  boxShadow: AppTokens.shadowSm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('What happens next?',
                        style: TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 13),
                    if (failed) ...[
                      _step(c, '1', 'Saved on this device', 'Nothing was lost'),
                      _step(c, '2', 'Not accepted yet', 'Check the message above'),
                      _step(c, '3', 'Try again or delete', 'Your draft is in My Requests', last: true),
                    ] else if (waiting) ...[
                      _step(c, '1', 'Waiting for internet', 'Saved until your connection returns'),
                      _step(c, '2', 'Automatic submission', 'We’ll send it and assign a BF- reference'),
                      _step(c, '3', 'Staff review', 'Then the barangay office takes over', last: true),
                    ] else ...[
                      _step(c, '1', 'Staff review', 'Your details and attachments are checked'),
                      _step(c, '2', 'Processing', 'The document is prepared and approved'),
                      _step(c, '3', 'Pickup', 'You’ll be notified when it’s ready', last: true),
                    ],
                  ],
                ),
              ),
            ),
            SoftRise(
              delay: 280.ms,
              child: failed
                  ? FlowButton(
                      label: 'Try again',
                      icon: Icons.refresh,
                      full: true,
                      onTap: () => _retry(context),
                    )
                  : FlowButton(
                      label: waiting ? 'View my request' : 'Track my request',
                      full: true,
                      // A queued draft has no server id yet, so it can't be
                      // tracked — open the saved copy instead of dumping the
                      // resident on the list to hunt for it.
                      onTap: waiting && id != null
                          ? () => onNavigate('draft', draftId: id)
                          : trackId != null
                              ? () => onNavigate('detail', requestId: trackId)
                              : () => onNavigate('requests')),
            ),
            const SizedBox(height: 6),
            SoftRise(
              delay: 320.ms,
              child: FlowButton(label: 'Back to home', ghost: true, full: true, onTap: () => onNavigate('home')),
            ),
          ],
        ),
      ),
    );
  }

  Widget _step(AppColors c, String n, String title, String sub,
      {bool last = false}) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 27,
            height: 27,
            decoration: BoxDecoration(
              color: c.primarySoft,
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: Text(n,
                style: TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.primary)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.ink)),
                Text(sub, style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
