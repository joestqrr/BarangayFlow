// Requirements + Form + Success — live API, exact Figma v2 styling.
import 'dart:ui';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../api/api_client.dart';
import '../../api/document_schema.dart';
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

  /// The resident's own request for this document that is still in flight.
  /// Checked before the form opens, because filing a second one is refused and
  /// finding that out after filling a long form is a bad trade.
  Map<String, dynamic>? _openRequest;

  static const _terminalStatuses = {'Completed', 'Rejected', 'Cancelled'};

  @override
  void initState() {
    super.initState();
    _future = _load();
    _findOpenRequest();
  }

  /// Best effort: an offline device simply shows "Start request", and the
  /// submit call is still refused by the server if one is already open.
  Future<void> _findOpenRequest() async {
    try {
      final res = await widget.api.get(
        '/api/requests',
        query: {'document_type_id': '${widget.docId}', 'per_page': '20'},
      );
      final rows = (res['data'] as List? ?? const [])
          .whereType<Map>()
          .map((row) => Map<String, dynamic>.from(row));
      for (final row in rows) {
        if (_terminalStatuses.contains(row['status'])) continue;
        if (!mounted) return;
        setState(() => _openRequest = row);
        return;
      }
    } catch (_) {
      // Offline or the list is unavailable; the server is still the authority.
    }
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
    final schema = DocumentSchema.fromDocumentType(doc);
    // Slots come from the published version, so the checklist below is the
    // same list the form will ask for — no second hardcoded copy to drift.
    final slots = schema.slots.isNotEmpty
        ? schema.slots
        : [
            for (final r in List<Map<String, dynamic>>.from(
                doc['requirements'] as List? ?? []))
              DocSlot.tryParse(r),
          ].whereType<DocSlot>().toList();
    final questions = schema.fields.length;
    final eligibility = '${doc['eligibility_note'] ?? ''}'.trim();
    final instructions = '${doc['instructions'] ?? ''}'.trim();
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
                      Text(
                          slots.isEmpty
                              ? 'Nothing to prepare — this one is answered entirely on the form.'
                              : 'Have these ready. You can attach them after filling in the form.',
                          style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
                      const SizedBox(height: 16),
                      for (final slot in slots)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                  slot.required
                                      ? Icons.check_circle_outline
                                      : Icons.add_circle_outline,
                                  color: slot.required ? c.green : c.muted,
                                  size: 22),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(slot.label,
                                        style: const TextStyle(
                                            fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                                    Text(
                                        [
                                          slot.required ? 'Required' : 'Optional',
                                          slot.acceptLabel,
                                          if (slot.maxMb != null) 'up to ${slot.maxMb} MB',
                                        ].join(' \u00b7 '),
                                        style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (questions > 0)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.edit_note, color: c.primary, size: 22),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('$questions question${questions == 1 ? '' : 's'} to answer',
                                        style: const TextStyle(
                                            fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                                    Text('Asked by ${doc['name']} version ${schema.version}',
                                        style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (eligibility.isNotEmpty)
                        _note(c, 'Who can request this', eligibility),
                      if (instructions.isNotEmpty)
                        _note(c, 'How to claim it', instructions),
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
                child: _openRequest == null
                    ? FlowButton(
                        label: 'Start request',
                        trailingIcon: Icons.arrow_forward,
                        full: true,
                        onTap: () =>
                            widget.onNavigate('form', docId: widget.docId),
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 9),
                            child: Row(
                              children: [
                                Icon(Icons.schedule,
                                    size: 16, color: c.primary),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    'You already have an open request for this '
                                    'document (${_openRequest!['reference_number']}).',
                                    style: TextStyle(
                                      fontSize: AppTokens.fsSmall,
                                      color: c.inkSoft,
                                      height: 1.35,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          FlowButton(
                            label: 'View open request',
                            secondary: true,
                            full: true,
                            onTap: () => widget.onNavigate(
                              'detail',
                              requestId: _openRequest!['id'] as int,
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _note(AppColors c, String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: c.primary, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                Text(body,
                    style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted, height: 1.5)),
              ],
            ),
          ),
        ],
      ),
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
//
// Phase B: the questions and the file slots come from the document type's
// **published schema**, so two barangays can ask different things for the
// same service without a new build. The backend validates every answer again
// (`services/catalog.validate_form_data`); the checks here only save a round
// trip.
/// Keeps a value inside [lo]..[hi]. Used for the date picker, which asserts
/// rather than clamps when handed an out-of-range initial date.
DateTime _clampDate(DateTime d, DateTime lo, DateTime hi) {
  if (d.isBefore(lo)) return lo;
  if (d.isAfter(hi)) return hi;
  return d;
}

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
  /// Legacy free-text purpose. Only rendered when the published schema does
  /// not already ask for `purpose` — the server copies that answer into the
  /// same column, so the resident is never asked twice.
  final purpose = TextEditingController();
  String? requestType;
  bool busy = false;
  String? error;
  bool _dragHover = false;
  int step = 0;

  /// Name of the document being requested. Loaded from the same cached
  /// document-type the Requirements screen fetched, so the form header and
  /// review never hardcode a type the resident didn't pick.
  String docName = '';
  String docDescription = '';
  DocumentSchema schema = DocumentSchema.empty;
  bool _schemaLoaded = false;

  /// Answers by schema field key. Values are String, double or bool.
  final Map<String, dynamic> answers = {};
  final Map<String, TextEditingController> _controllers = {};

  /// One picked file per attachment slot key.
  final Map<String, PlatformFile> picked = {};

  /// Field key → message, from the last local (UX) validation pass.
  Map<String, String> fieldErrors = {};

  /// Scroll targets, so a failed validation can bring the topmost problem into
  /// view instead of only flagging it off-screen.
  final Map<String, GlobalKey> _fieldKeys = {};
  GlobalKey _keyFor(String fieldKey) =>
      _fieldKeys.putIfAbsent(fieldKey, () => GlobalKey());

  /// Drops one field's message, and the summary banner with it — the banner
  /// reads "complete the highlighted fields", which stops being true the moment
  /// the last highlight clears. Call inside setState.
  void _clearFieldErrorInPlace(String fieldKey) {
    fieldErrors.remove(fieldKey);
    if (fieldErrors.isEmpty) error = null;
  }

  /// Same, for callers with no other reason to rebuild.
  void _clearFieldError(String fieldKey) {
    if (!fieldErrors.containsKey(fieldKey) && error == null) return;
    setState(() => _clearFieldErrorInPlace(fieldKey));
  }

  /// Field keys in the order they appear, so "the first problem" is the one
  /// nearest the top of the form.
  Iterable<String> _errorOrder() sync* {
    for (final f in schema.fields) {
      if (fieldErrors.containsKey(f.key)) yield f.key;
    }
    // Only when it is the legacy free-text field, not a schema question that
    // happens to be keyed `purpose`.
    if (!schema.hasPurposeField && fieldErrors.containsKey('purpose')) {
      yield 'purpose';
    }
    if (fieldErrors.containsKey('attachment:')) yield 'attachment:';
    for (final slot in schema.slots) {
      final key = 'attachment:${slot.key}';
      if (fieldErrors.containsKey(key)) yield key;
    }
  }

  void _scrollToFirstError() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final key in _errorOrder()) {
        final target = _fieldKeys[key]?.currentContext;
        if (target == null || !target.mounted) continue;
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 280),
          curve: AppTokens.ease,
          alignment: 0.08,
        );
        return;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _loadDoc();
  }

  Future<void> _loadDoc() async {
    Map<String, dynamic>? doc;
    try {
      final res = await fetchPersisted(
          '/api/document-types/${widget.docId}',
          () => widget.api.get('/api/document-types/${widget.docId}'));
      doc = Map<String, dynamic>.from(res['data'] as Map);
    } catch (_) {
      // Offline: fall back to the cached catalog entry (which carries the
      // schema cached when the resident opened Requirements).
      doc = await cachedDocumentType(widget.docId);
    }
    if (!mounted) return;
    final loaded = DocumentSchema.fromDocumentType(doc ?? const {});
    setState(() {
      docName = '${doc?['name'] ?? ''}'.trim();
      docDescription = '${doc?['description'] ?? ''}'.trim();
      schema = loaded;
      _schemaLoaded = true;
      for (final f in loaded.fields) {
        if (f.isText) {
          _controllers[f.key] ??= TextEditingController();
        }
      }
    });
  }

  @override
  void dispose() {
    purpose.dispose();
    for (final ctl in _controllers.values) {
      ctl.dispose();
    }
    super.dispose();
  }

  DocSlot? _firstMissingSlot() {
    for (final slot in schema.slots) {
      if (slot.required && !picked.containsKey(slot.key)) return slot;
    }
    return null;
  }

  int get _maxUploadMb {
    // The global cap is 5 MB; a slot may ask for less.
    return 5;
  }

  Future<void> _pickFile({DocSlot? slot}) async {
    final extensions = slot?.pickerExtensions ?? const ['jpg', 'jpeg', 'png', 'pdf'];
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: extensions,
    );
    if (file == null) return;
    final len = await file.length() ?? file.lengthSync() ?? 0;
    final limitMb = slot?.maxMb ?? _maxUploadMb;
    final cap = (slot?.maxMb != null && slot!.maxMb! < _maxUploadMb)
        ? limitMb
        : _maxUploadMb;
    if (len > cap * 1024 * 1024) {
      setState(() => error = '“${file.name}” exceeds the $cap MB limit.');
      return;
    }
    final ext = file.name.toLowerCase().split('.').last;
    final accepted = slot?.pickerExtensions ??
        const ['jpg', 'jpeg', 'png', 'pdf'];
    if (slot != null && !accepted.contains(ext)) {
      setState(() => error =
          '“${file.name}” is not accepted here. Use ${slot.acceptLabel}.');
      return;
    }
    setState(() {
      picked[slot?.key ?? ''] = file;
      error = null;
      if (slot != null) fieldErrors.remove('attachment:${slot.key}');
    });
  }

  /// Collected answers, blanks dropped — the same shape the server stores.
  Map<String, dynamic> _cleanAnswers() =>
      DocumentSchema.cleanAnswers(schema, answers);

  /// The value the server will keep in the legacy `purpose` column.
  String _purposeValue() {
    final fromSchema = answers['purpose'];
    if (fromSchema != null && '$fromSchema'.trim().isNotEmpty) {
      return '$fromSchema'.trim();
    }
    return purpose.text.trim();
  }

  bool _validate() {
    final errors = <String, String>{};
    if (!schema.hasPurposeField && purpose.text.trim().isEmpty) {
      errors['purpose'] = 'Please tell us what the document is for.';
    }
    errors.addAll(schema.validateAnswers(answers));
    for (final slot in schema.slots) {
      if (slot.required && !picked.containsKey(slot.key)) {
        errors['attachment:${slot.key}'] = '${slot.label} is required.';
      }
    }
    setState(() {
      fieldErrors = errors;
      error = errors.isEmpty ? null : 'Please complete the highlighted fields.';
    });
    if (errors.isNotEmpty) _scrollToFirstError();
    return errors.isEmpty;
  }

  void _goToReview() {
    if (!_validate()) return;
    setState(() => step = 1);
  }

  Future<void> _submit() async {
    if (step != 1) return;
    if (!_validate()) {
      setState(() => step = 0);
      return;
    }
    final formData = _cleanAnswers();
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
        purpose: _purposeValue(),
        requestType: requestType,
        formData: formData,
      );
      // New request (or a draft about to become one), so cached lists are stale.
      invalidateApiCache('/api/requests');

      if (outcome.isQueued) {
        final draft = outcome.draft!;
        if (picked.isNotEmpty && mounted) {
          // Files are not queued offline: the attachment endpoint needs a
          // server-side request id that does not exist yet.
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Saved offline. Add the ${picked.length} file'
                '${picked.length == 1 ? '' : 's'} from the request after it is submitted.'),
            duration: const Duration(seconds: 6),
          ));
        }
        widget.onNavigate('queued', refNo: draft.localRef, draftId: draft.id);
        return;
      }

      final data = outcome.request!;
      final int id = data['id'] as int;
      final failed = <String>[];
      for (final entry in picked.entries) {
        try {
          final fields = <String, String>{
            if (entry.key.isNotEmpty) 'requirement_key': entry.key,
          };
          if (entry.value.path != null && !kIsWeb) {
            await widget.api.upload(
              '/api/requests/$id/attachments',
              entry.value.path!,
              'file',
              fields: fields,
            );
          } else {
            final bytes = await entry.value.readAsBytes();
            await widget.api.uploadBytes(
              '/api/requests/$id/attachments',
              bytes,
              entry.value.name,
              'file',
              fields: fields,
            );
          }
        } on ApiException catch (e) {
          // The request itself was created; only a file failed. The form is
          // about to be replaced by Success, so a setState error would never
          // render — collect it and show a SnackBar instead.
          failed.add('${entry.value.name}: ${e.message}');
        }
      }
      // Uploads changed the checklist too; drop any detail/list copy fetched
      // while the loop was running so tracking opens with the files showing.
      invalidateApiCache('/api/requests');
      if (failed.isNotEmpty && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              'Request created, but ${failed.length} file'
              '${failed.length == 1 ? '' : 's'} failed — ${failed.first}. '
              'Open the request to add it.'),
          duration: const Duration(seconds: 6),
        ));
      }
      widget.onNavigate('success',
          requestId: id, refNo: data['reference_number'] as String);
    } on ApiException catch (e) {
      // Phase D: the identity gate refused this submission. Queuing it would
      // only move the refusal to the next sync (it is a 403, not a network
      // failure, so `OfflineSync` rethrows rather than parking it) — send the
      // resident to the check instead.
      if (e.code == 'verification_required') {
        if (!mounted) return;
        setState(() => busy = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(e.message),
          duration: const Duration(seconds: 5),
        ));
        widget.onNavigate('verification');
        return;
      }
      if (e.errors.isNotEmpty) {
        // The server is the authority: put its field-level messages on the
        // inputs that caused them and return to the questions so the resident
        // can fix them.
        setState(() {
          fieldErrors = {
            for (final entry in e.errors.entries)
              if (!entry.key.startsWith('attachment:'))
                entry.key: entry.value,
          };
          error = e.message;
          step = 0;
        });
      } else {
        setState(() => error = e.message);
      }
    } catch (_) {
      setState(() => error = 'Could not reach the server.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// True once the resident has typed or attached anything worth keeping.
  /// Drives the discard guard on every way out of the form.
  bool get _hasUnsavedWork {
    if (purpose.text.trim().isNotEmpty) return true;
    if (requestType != null) return true;
    if (picked.isNotEmpty) return true;
    for (final v in answers.values) {
      if (v is bool) {
        if (v) return true;
      } else if ('$v'.trim().isNotEmpty) {
        return true;
      }
    }
    return false;
  }

  /// The one way out of this screen, shared by the header back arrow, the
  /// bottom Back button and the system back gesture.
  ///
  /// Everything typed into this form lives in `State`, so leaving without a
  /// word destroyed the whole request. Step 1 just steps back to the
  /// questions (nothing is lost there); step 0 asks first when there is
  /// something to lose.
  Future<void> _leave() async {
    if (busy) return;
    if (step == 1) {
      setState(() => step = 0);
      return;
    }
    if (_hasUnsavedWork) {
      final c = AppColors.of(context);
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Discard this request?'),
          content: const Text(
              'The details you filled in have not been sent to the barangay '
              'office and will be lost.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Keep editing')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text('Discard', style: TextStyle(color: c.red))),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    widget.onNavigate('requirements', docId: widget.docId);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final content = Column(
      children: [
        FloatingBackHeader(onBack: _leave),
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
                              ? (docDescription.isEmpty
                                  ? 'Answer the questions below.'
                                  : docDescription)
                              : 'Check everything looks right before you send it.',
                          style: TextStyle(fontSize: AppTokens.fsBody, color: c.muted)),
                    ],
                  ),
                ),
                if (step == 0) ...[
                  if (!_schemaLoaded) ...[
                    const SizedBox(height: 20),
                    const ShimmerCard(height: 180, radius: 20),
                  ] else ...[
                    const SizedBox(height: 20),
                    // Schema fields first, in the order the barangay chose.
                    for (int i = 0; i < schema.fields.length; i++)
                      Padding(
                        key: _keyFor(schema.fields[i].key),
                        padding: const EdgeInsets.only(bottom: 17),
                        child: SoftRise(
                          delay: Duration(milliseconds: 60 + (i * 30).clamp(0, 200)),
                          child: _fieldInput(schema.fields[i]),
                        ),
                      ),
                    // No `purpose` in the schema: keep the v0.1 free-text ask.
                    if (!schema.hasPurposeField) ...[
                      SoftRise(
                        key: _keyFor('purpose'),
                        delay: 80.ms,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Purpose of request',
                                style: TextStyle(
                                    fontSize: AppTokens.fsSmall,
                                    fontWeight: FontWeight.w700,
                                    color: c.inkSoft)),
                            const SizedBox(height: 7),
                            TextField(
                              controller: purpose,
                              maxLines: 4,
                              style: const TextStyle(fontSize: AppTokens.fsSmall),
                              onChanged: (_) => _clearFieldError('purpose'),
                              decoration: InputDecoration(
                                hintText: 'e.g. Employment requirement',
                                errorText: fieldErrors['purpose'],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 17),
                    ],
                    SoftRise(
                      delay: 120.ms,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Request type',
                              style: TextStyle(
                                  fontSize: AppTokens.fsSmall,
                                  fontWeight: FontWeight.w700,
                                  color: c.inkSoft)),
                          const SizedBox(height: 7),
                          DropdownButtonFormField<String>(
                            initialValue: requestType,
                            hint: Text('Select a request type',
                                style: TextStyle(fontSize: AppTokens.fsSmall)),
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
                    ..._attachmentSection(),
                  ],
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
                      onTap: _leave,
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

    // The form owns the back gesture: ResidentApp skips 'form' in its own
    // PopScope so exactly one guard runs (two blocking PopScopes on one route
    // would both fire and navigate twice).
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _leave();
      },
      child: content,
    );
  }

  // ── one input per schema field ───────────────────────────
  Widget _fieldInput(DocField f) {
    final c = AppColors.of(context);
    final label = f.required ? '${f.label} *' : f.label;
    final hint = f.helpText;
    final errorText = fieldErrors[f.key];

    Widget labelBlock() => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: AppTokens.fsSmall,
                    fontWeight: FontWeight.w700,
                    color: c.inkSoft)),
            if (hint != null) ...[
              const SizedBox(height: 2),
              Text(hint,
                  style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
            ],
            const SizedBox(height: 7),
          ],
        );

    if (f.isCheckbox) {
      // Material (not a decorated Container): a ListTile paints its ink on the
      // nearest Material ancestor, and a DecoratedBox in between trips Flutter's
      // "ink splashes may be invisible" assertion.
      return Material(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: errorText != null ? c.red : c.borderSoft),
        ),
        clipBehavior: Clip.antiAlias,
        child: CheckboxListTile(
          value: answers[f.key] == true,
          onChanged: (v) => setState(() {
            answers[f.key] = v == true;
            _clearFieldErrorInPlace(f.key);
          }),
          controlAffinity: ListTileControlAffinity.leading,
          dense: true,
          title: Text(label,
              style: const TextStyle(
                  fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
          subtitle: errorText != null
              ? Text(errorText, style: TextStyle(fontSize: AppTokens.fsMeta, color: c.red))
              : (hint != null
                  ? Text(hint, style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted))
                  : null),
        ),
      );
    }

    if (f.isSelect) {
      final current = answers[f.key];
      final valid = f.options.contains('$current');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          labelBlock(),
          DropdownButtonFormField<String>(
            initialValue: valid ? '$current' : null,
            isExpanded: true,
            hint: Text('Choose one', style: TextStyle(fontSize: AppTokens.fsSmall)),
            style: TextStyle(fontSize: AppTokens.fsSmall, color: c.ink),
            decoration: InputDecoration(errorText: errorText),
            items: f.options
                .map((o) => DropdownMenuItem(value: o, child: Text(o, overflow: TextOverflow.ellipsis)))
                .toList(),
            onChanged: (v) => setState(() {
              answers[f.key] = v;
              _clearFieldErrorInPlace(f.key);
            }),
          ),
        ],
      );
    }

    final ctl = _controllers[f.key] ??= TextEditingController();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        labelBlock(),
        TextField(
          controller: ctl,
          maxLines: f.isLongText ? 4 : 1,
          keyboardType: f.isNumber
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          style: const TextStyle(fontSize: AppTokens.fsSmall),
          onChanged: (v) {
            answers[f.key] = v;
            _clearFieldError(f.key);
          },
          decoration: InputDecoration(
            hintText: switch (f.type) {
              'date' => 'YYYY-MM-DD',
              'number' => '0',
              _ => null,
            },
            errorText: errorText,
            suffixIcon: f.isDate
                ? IconButton(
                    tooltip: 'Pick a date',
                    icon: Icon(Icons.calendar_today_outlined, size: 18, color: c.primary),
                    onPressed: () async {
                      final now = DateTime.now();
                      final firstDate = DateTime(1900);
                      final lastDate = DateTime(now.year + 1, 12, 31);
                      // A typed 1899-06-01 or 2099-01-01 parses fine but sits
                      // outside the pickable range, and showDatePicker asserts
                      // on that instead of opening.
                      final initial = _clampDate(
                        DateTime.tryParse(ctl.text.trim()) ??
                            DateTime(now.year - 18, now.month, now.day),
                        firstDate,
                        lastDate,
                      );
                      final chosen = await showDatePicker(
                        context: context,
                        initialDate: initial,
                        firstDate: firstDate,
                        lastDate: lastDate,
                      );
                      if (chosen == null) return;
                      final iso = chosen.toIso8601String().split('T').first;
                      ctl.text = iso;
                      setState(() {
                        answers[f.key] = iso;
                        _clearFieldErrorInPlace(f.key);
                      });
                    },
                  )
                : null,
          ),
        ),
      ],
    );
  }

  // ── attachment slots ─────────────────────────────────────
  List<Widget> _attachmentSection() {
    final c = AppColors.of(context);
    if (schema.slots.isEmpty) {
      // Phase A shape: a type with no slots still accepts one optional file.
      return [
        SoftRise(
          key: _keyFor('attachment:'),
          delay: 160.ms,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Supporting documents',
                  style: TextStyle(
                      fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.inkSoft)),
              const SizedBox(height: 7),
              _uploadCard(
                label: 'Tap to upload a file',
                caption: 'JPG, PNG or PDF · Max 5 MB',
                file: picked[''],
                hasError: false,
                onTap: () => _pickFile(),
                onClear: picked.containsKey('')
                    ? () => setState(() => picked.remove(''))
                    : null,
              ),
            ],
          ),
        ),
      ];
    }
    return [
      SoftRise(
        delay: 160.ms,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Supporting documents',
                style: TextStyle(
                    fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700, color: c.inkSoft)),
            const SizedBox(height: 4),
            Text(
                '${schema.slots.where((s) => s.required).length} required · '
                '${schema.slots.where((s) => !s.required).length} optional',
                style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
            const SizedBox(height: 10),
            for (final slot in schema.slots)
              Padding(
                key: _keyFor('attachment:${slot.key}'),
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                              slot.required ? '${slot.label} *' : slot.label,
                              style: TextStyle(
                                  fontSize: AppTokens.fsSmall,
                                  fontWeight: FontWeight.w700,
                                  color: c.inkSoft)),
                        ),
                        if (!slot.required) ...[
                          const SizedBox(width: 6),
                          Text('optional',
                              style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    _uploadCard(
                      label: 'Tap to upload',
                      caption: [
                        slot.acceptLabel,
                        if (slot.maxMb != null) 'Max ${slot.maxMb} MB',
                      ].join(' · '),
                      file: picked[slot.key],
                      hasError: fieldErrors.containsKey('attachment:${slot.key}'),
                      errorText: fieldErrors['attachment:${slot.key}'],
                      onTap: () => _pickFile(slot: slot),
                      onClear: picked.containsKey(slot.key)
                          ? () => setState(() => picked.remove(slot.key))
                          : null,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }

  Widget _uploadCard({
    required String label,
    required String caption,
    required PlatformFile? file,
    required bool hasError,
    required VoidCallback onTap,
    String? errorText,
    VoidCallback? onClear,
  }) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MouseRegion(
          onEnter: (_) => setState(() => _dragHover = true),
          onExit: (_) => setState(() => _dragHover = false),
          child: GestureDetector(
            onTap: onTap,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: AppTokens.ease,
              constraints: const BoxConstraints(minHeight: 110),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
              // Color/border change only — no shift (flickers).
              decoration: BoxDecoration(
                color: _dragHover ? c.primarySoft : c.uploadBg,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                border: Border.all(
                  color: hasError
                      ? c.red
                      : (_dragHover ? c.primary : c.uploadBorder),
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
                      file == null ? Icons.upload_file : Icons.check_circle,
                      color: file == null ? c.primary : c.green,
                      size: 22,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(file == null ? label : file.name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          fontSize: AppTokens.fsSmall, fontWeight: FontWeight.w700)),
                  Text(caption,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
                  if (onClear != null)
                    GestureDetector(
                      onTap: onClear,
                      behavior: HitTestBehavior.opaque,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                        child: Text('Remove',
                            style: TextStyle(
                                fontSize: AppTokens.fsMeta,
                                fontWeight: FontWeight.w700,
                                color: c.red)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 5, left: 4),
            child: Text(errorText,
                style: TextStyle(fontSize: AppTokens.fsMeta, color: c.red)),
          ),
      ],
    );
  }

  Widget _missingSlotBanner(AppColors c, DocSlot slot) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration:
          BoxDecoration(color: c.orangeSoft, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          Icon(Icons.attach_file, size: 18, color: c.orange),
          const SizedBox(width: 8),
          Expanded(
            child: Text('Attach ${slot.label} before submitting.',
                style: TextStyle(fontSize: AppTokens.fsSmall, color: c.orange)),
          ),
        ],
      ),
    );
  }

  /// Step 2 summary — every row can be edited without losing input.
  Widget _reviewCard() {
    final c = AppColors.of(context);
    final missing = _firstMissingSlot();
    final answered = <DocField, String>{};
    for (final f in schema.fields) {
      final value = answers[f.key];
      if (f.isCheckbox) {
        answered[f] = value == true ? 'Yes' : 'No';
        continue;
      }
      final text = value == null ? '' : '$value'.trim();
      if (text.isNotEmpty) answered[f] = text;
    }
    return Column(
      children: [
        Container(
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
                              style: TextStyle(
                                  fontSize: AppTokens.fsSmall,
                                  fontWeight: FontWeight.w700,
                                  color: c.primary)),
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
              // No per-row Edit here: every answer lives on the same form
              // step, so an inline link could only repeat the step-0 jump the
              // header "Edit" and the footer "Edit details" already offer.
              for (final entry in answered.entries)
                _reviewRow(
                  icon: entry.key.isCheckbox ? Icons.verified_outlined : Icons.notes_outlined,
                  label: entry.key.label,
                  value: entry.value,
                ),
              if (!schema.hasPurposeField)
                _reviewRow(
                  icon: Icons.notes_outlined,
                  label: 'Purpose of request',
                  value: purpose.text.trim().isEmpty ? '—' : purpose.text.trim(),
                  placeholder: purpose.text.trim().isEmpty,
                ),
              _reviewRow(
                icon: Icons.category_outlined,
                label: 'Request type',
                value: requestType ?? 'Not specified',
                placeholder: requestType == null,
              ),
              for (final slot in schema.slots)
                _reviewRow(
                  icon: picked.containsKey(slot.key)
                      ? Icons.check_circle
                      : Icons.upload_file,
                  iconColor: picked.containsKey(slot.key) ? c.green : c.primary,
                  label: slot.label,
                  value: picked[slot.key]?.name ??
                      (slot.required ? 'Required — not attached' : 'None attached'),
                  placeholder: picked[slot.key] == null,
                  actionLabel: picked.containsKey(slot.key) ? 'Change' : 'Add',
                  onAction: () async {
                    await _pickFile(slot: slot);
                  },
                  onClear: picked.containsKey(slot.key)
                      ? () => setState(() => picked.remove(slot.key))
                      : null,
                ),
              if (schema.slots.isEmpty)
                _reviewRow(
                  icon: picked.containsKey('') ? Icons.check_circle : Icons.upload_file,
                  iconColor: picked.containsKey('') ? c.green : c.primary,
                  label: 'Supporting document',
                  value: picked['']?.name ?? 'None attached',
                  // The file row keeps an inline action: attaching a file here
                  // is real work done in place, not a jump the header/footer
                  // buttons could do for the resident.
                  placeholder: !picked.containsKey(''),
                  actionLabel: picked.containsKey('') ? 'Change' : 'Add',
                  onAction: () async {
                    await _pickFile();
                  },
                  onClear: picked.containsKey('')
                      ? () => setState(() => picked.remove(''))
                      : null,
                ),
            ],
          ),
        ),
        if (missing != null) ...[
          const SizedBox(height: 10),
          _missingSlotBanner(c, missing),
        ],
      ],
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
