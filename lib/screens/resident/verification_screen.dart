// Resident identity check (Phase D).
//
// Everything the screen shows comes from `/api/verification/me`: the status,
// the label, the reason, the slots and the accepted ID types. The screen never
// says "verified" on its own — only the server can move an account there.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../api/api_client.dart';
import '../../api/verification.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/figma_motion.dart';

class VerificationScreen extends StatefulWidget {
  const VerificationScreen({
    super.key,
    required this.api,
    required this.onBack,
    this.onChanged,
    this.standalone = true,
  });

  final ApiClient api;
  final VoidCallback onBack;

  /// Called after a successful submission so Home can refresh its banner and
  /// unlock the "New request" path without a manual reload.
  final VoidCallback? onChanged;

  /// The resident shell embeds pages without their own Scaffold.
  final bool standalone;

  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  late VerificationApi _verification;
  late Future<VerificationSummary> _future;
  final _idNumber = TextEditingController();
  final Map<String, PlatformFile> _picked = {};
  String? _idType;
  bool _busy = false;
  String? _error;
  Map<String, String> _fieldErrors = const {};
  String? _done;

  @override
  void initState() {
    super.initState();
    _verification = VerificationApi(widget.api);
    _future = _load();
  }

  /// Loads the status and carries the registration ID into the form, so the
  /// resident is not asked to pick the same card twice. Runs before the first
  /// build of the form, so assigning `_idType` here needs no setState.
  Future<VerificationSummary> _load() async {
    final summary = await _verification.load();
    _idType ??= summary.registeredId?.acceptedType;
    return summary;
  }

  @override
  void dispose() {
    _idNumber.dispose();
    super.dispose();
  }

  void _reload() {
    setState(() {
      _future = _load();
      _done = null;
    });
  }

  Future<void> _pick(EvidenceSlot slot) async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'pdf'],
    );
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) {
      setState(() => _error = '“${file.name}” is larger than 5 MB.');
      return;
    }
    setState(() {
      _picked[slot.key] = file;
      _error = null;
      _fieldErrors = {..._fieldErrors}..remove(slot.key);
    });
  }

  Future<void> _submit(VerificationSummary summary, {required bool resubmit}) async {
    final missing = [
      for (final slot in summary.slots)
        if (slot.required && !_picked.containsKey(slot.key)) slot.label,
    ];
    if (missing.isNotEmpty) {
      setState(() =>
          _error = 'Please attach: ${missing.join(', ')}.');
      return;
    }
    if (_idType == null) {
      setState(() => _error = 'Choose the ID you are sending.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _fieldErrors = const {};
    });
    try {
      final parts = <String, UploadPart>{};
      for (final entry in _picked.entries) {
        parts[entry.key] = UploadPart(
          entry.key,
          await entry.value.readAsBytes(),
          entry.value.name,
        );
      }
      final updated = await _verification.submit(
        idType: _idType!,
        idNumber: _idNumber.text,
        files: parts,
        resubmit: resubmit,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _picked.clear();
        _idNumber.clear();
        _done = updated.awaitingReview
            ? 'Sent. Barangay staff will review it and you will get a notification.'
            : 'Saved.';
        _future = Future.value(updated);
      });
      widget.onChanged?.call();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
        // The server keys slot problems by slot name, so they land under the
        // right upload box instead of one generic banner.
        _fieldErrors = e.errors;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Could not send right now. Check the connection and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = FutureBuilder<VerificationSummary>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.fromLTRB(18, 20, 18, 32),
            child: Column(
              children: [
                ShimmerCard(height: 120, radius: 24),
                SizedBox(height: 14),
                ShimmerCard(height: 220, radius: 20),
              ],
            ),
          );
        }
        if (snap.hasError) {
          final message = snap.error is ApiException
              ? (snap.error as ApiException).message
              : 'Could not load your verification.';
          return Padding(
            padding: const EdgeInsets.all(20),
            child: LoadError(message: message, onRetry: _reload),
          );
        }
        return _content(snap.data!);
      },
    );
    if (!widget.standalone) return body;
    return Scaffold(
      backgroundColor: AppColors.of(context).canvas,
      appBar: AppBar(
        backgroundColor: AppColors.of(context).canvas,
        elevation: 0,
        title: const Text('Identity check'),
        leading: IconButton(
          onPressed: widget.onBack,
          // Icon-only: without a tooltip this arrow reaches a screen reader
          // as an unnamed "button".
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ),
      body: body,
    );
  }

  Widget _content(VerificationSummary summary) {
    final c = AppColors.of(context);
    final canSubmit = summary.needsSubmission && summary.policy.collectsEvidence;
    final resubmit = summary.status != 'not_submitted';

    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 40),
      children: [
        if (_done != null)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.greenSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(children: [
              Icon(Icons.check_circle_outline_rounded, size: 18, color: c.green),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_done!,
                    style: TextStyle(fontSize: 12.5, color: c.ink, height: 1.35)),
              ),
            ]),
          ),
        _StatusCard(summary: summary),
        if (summary.reason != null && summary.reason!.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.redSoft,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'Staff note: ${summary.reason}',
              style: TextStyle(fontSize: 12.5, color: c.ink, height: 1.35),
            ),
          ),
        ],
        if (!summary.policy.collectsEvidence) ...[
          const SizedBox(height: 16),
          Text(
            'This barangay does not collect identity documents. You can file '
            'requests without one.',
            style: TextStyle(fontSize: 13, height: 1.5, color: c.muted),
          ),
        ],
        if (summary.awaitingReview) ...[
          const SizedBox(height: 16),
          _Note(
            icon: Icons.hourglass_top_rounded,
            text: 'Your documents are queued for review. You will get a '
                'notification when staff decide.',
          ),
        ],
        if (canSubmit) ...[
          const SizedBox(height: 18),
          const Eyebrow('What we need'),
          const SizedBox(height: 10),
          if (summary.registeredId != null) ...[
            _Note(
              icon: Icons.badge_outlined,
              text: [
                'From your registration: ${summary.registeredId!.type}',
                if (summary.registeredId!.last4 != null &&
                    summary.registeredId!.last4!.isNotEmpty)
                  'ending ${summary.registeredId!.last4}',
                '. You only need to attach a photo of it here.',
              ].join(),
            ),
            const SizedBox(height: 10),
          ],
          if (summary.policy.acceptedIdTypes.isNotEmpty) ...[
            _IdTypeField(
              options: summary.policy.acceptedIdTypes,
              value: _idType,
              onChanged: (v) => setState(() => _idType = v),
            ),
            const SizedBox(height: 10),
            _PlainField(
              controller: _idNumber,
              hint: 'ID number (optional — only the last 4 digits are kept)',
            ),
            const SizedBox(height: 10),
          ],
          for (final slot in summary.slots) ...[
            _SlotPicker(
              slot: slot,
              file: _picked[slot.key],
              error: _fieldErrors[slot.key],
              onPick: () => _pick(slot),
            ),
            const SizedBox(height: 10),
          ],
          if (_error != null) ...[
            const SizedBox(height: 2),
            _Note(icon: Icons.error_outline_rounded, text: _error!, danger: true),
            const SizedBox(height: 10),
          ],
          FlowButton(
            label: _busy
                ? 'Sending…'
                : resubmit
                    ? 'Send new documents'
                    : 'Submit for review',
            full: true,
            onTap: _busy ? null : () => _submit(summary, resubmit: resubmit),
          ),
          const SizedBox(height: 12),
          Text(
            'Only barangay staff can open these files, every view is logged, '
            'and they are deleted after '
            '${summary.policy.retentionDays ?? 90} days.',
            style: TextStyle(fontSize: 11.5, height: 1.5, color: c.mutedSoft),
          ),
        ],
        if (summary.verified) ...[
          const SizedBox(height: 18),
          FlowButton(
            label: 'Back to home',
            ghost: true,
            full: true,
            onTap: widget.onBack,
          ),
        ],
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.summary});

  final VerificationSummary summary;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final blocking = summary.blocksRequests;
    final chipColor = summary.verified
        ? c.greenSoft
        : blocking
            ? c.redSoft
            : c.surfaceSoft;
    final fg = summary.verified
        ? c.green
        : blocking
            ? c.red
            : c.muted;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                summary.verified
                    ? Icons.verified_user_outlined
                    : Icons.badge_outlined,
                size: 22,
                color: fg,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  summary.label.isEmpty ? 'Identity check' : summary.label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: c.ink,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: chipColor,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  summary.policy.collectsEvidence ? 'Required here' : 'Not required',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            summary.verified
                ? 'Barangay staff confirmed your identity. New requests are '
                    'accepted as normal.'
                : blocking
                    ? 'New requests stay locked until this check is approved. '
                        'Your existing requests are not affected.'
                    : 'No action needed right now.',
            style: TextStyle(fontSize: 12.5, height: 1.5, color: c.muted),
          ),
          if (summary.submittedAt != null) ...[
            const SizedBox(height: 8),
            Text(
              'Sent ${_date(summary.submittedAt!)}'
              '${summary.reviewedAt != null ? ' · reviewed ${_date(summary.reviewedAt!)}' : ''}',
              style: TextStyle(fontSize: 11.5, color: c.mutedSoft),
            ),
          ],
        ],
      ),
    );
  }

  static String _date(DateTime value) {
    final local = value.toLocal();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[local.month - 1]} ${local.day}, ${local.year}';
  }
}

class _IdTypeField extends StatelessWidget {
  const _IdTypeField({
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<String> options;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: c.fieldBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          hint: Text('Which ID are you sending?',
              style: TextStyle(fontSize: 13, color: c.muted)),
          items: [
            for (final option in options)
              DropdownMenuItem(value: option, child: Text(option)),
          ],
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _SlotPicker extends StatelessWidget {
  const _SlotPicker({
    required this.slot,
    required this.file,
    required this.onPick,
    this.error,
  });

  final EvidenceSlot slot;
  final PlatformFile? file;
  final VoidCallback onPick;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final picked = file != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onPick,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: picked ? c.greenSoft : c.uploadBg,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: error != null
                    ? c.red
                    : picked
                        ? c.green
                        : c.uploadBorder,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  picked ? Icons.check_circle_rounded : Icons.upload_file_rounded,
                  size: 20,
                  color: picked ? c.green : c.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        slot.label,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: c.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        picked
                            ? file!.name
                            : '${slot.acceptLabel} · up to 5 MB',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: c.muted),
                      ),
                    ],
                  ),
                ),
                if (picked)
                  Icon(Icons.swap_horiz_rounded, size: 17, color: c.muted),
              ],
            ),
          ),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 5, 0, 0),
            child: Text(error!,
                style: TextStyle(fontSize: 11.5, color: c.red)),
          ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text, this.danger = false});

  final IconData icon;
  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final color = danger ? c.red : c.muted;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 12.5, height: 1.45, color: color),
          ),
        ),
      ],
    );
  }
}
/// A single-line text field that keeps its own controller (the shared
/// `FlowField` is uncontrolled, and this screen needs the typed value back).
class _PlainField extends StatelessWidget {
  const _PlainField({required this.controller, required this.hint});

  final TextEditingController controller;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return TextFormField(
      controller: controller,
      style: TextStyle(fontSize: AppTokens.fsSmall, color: c.ink),
      decoration: InputDecoration(
        hintText: hint,
        filled: true,
        fillColor: c.fieldBg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
