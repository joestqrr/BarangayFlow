// Staff identity verification (Phase D): the review queue and the policy
// editor.
//
// Two permissions matter here and the server owns both: `verifications.review`
// (see evidence, decide) and `settings.edit` (publish a policy). This screen
// hides what the signed-in role cannot do; it does not protect anything.
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../api/api_client.dart';
import '../../api/auth_session.dart';
import '../../api/file_download.dart';
import '../../api/verification.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/async_widgets.dart';
import '../../widgets/common.dart';
import '../../widgets/figma_motion.dart';

const _decisionLabels = {
  'approve': 'Approve',
  'needs_resubmission': 'Ask again',
  'reject': 'Reject',
};

const _reasonRequired = {'needs_resubmission', 'reject'};

/// The staff review queue. Reachable by any account with
/// `verifications.review`, which is why it lives on its own view.
class VerificationQueuePage extends StatefulWidget {
  const VerificationQueuePage({super.key, required this.api});

  final ApiClient api;

  @override
  State<VerificationQueuePage> createState() => _VerificationQueuePageState();
}

class _VerificationQueuePageState extends State<VerificationQueuePage> {
  late StaffVerificationApi _api;
  late Future<List<VerificationQueueItem>> _future;
  String _filter = 'pending_review';

  @override
  void initState() {
    super.initState();
    _api = StaffVerificationApi(widget.api);
    _future = _api.queue(status: _filter);
  }

  void _reload([String? filter]) {
    setState(() {
      if (filter != null) _filter = filter;
      _future = _api.queue(status: _filter.isEmpty ? null : _filter);
    });
  }

  @override
  Widget build(BuildContext context) {
    const filters = {
      'pending_review': 'To review',
      'needs_resubmission': 'Asked again',
      'verified': 'Verified',
      'rejected': 'Rejected',
      '': 'All',
    };
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 4),
          child: Row(
            children: [
              for (final entry in filters.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _FilterChip(
                    label: entry.value,
                    active: _filter == entry.key,
                    onTap: () => _reload(entry.key),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<List<VerificationQueueItem>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(18),
                  child: Column(children: [
                    ShimmerCard(height: 96, radius: 18),
                    SizedBox(height: 10),
                    ShimmerCard(height: 96, radius: 18),
                  ]),
                );
              }
              if (snap.hasError) {
                final e = snap.error;
                return Padding(
                  padding: const EdgeInsets.all(18),
                  child: LoadError(
                    message: e is ApiException
                        ? e.message
                        : 'Could not load the review queue.',
                    onRetry: _reload,
                  ),
                );
              }
              final items = snap.data ?? const [];
              if (items.isEmpty) {
                // 'All' is the only unfiltered view; every other tab is a
                // status filter, and a request missing from a filtered tab
                // used to leave staff with "Nothing here right now." and no
                // way to widen the view.
                final filtered = _filter.isNotEmpty;
                return EmptyState(
                  icon: filtered
                      ? Icons.search_off_outlined
                      : Icons.verified_user_outlined,
                  text: filtered ? EmptyCopy.noMatch : EmptyCopy.nothingYet,
                  action: filtered
                      ? FigmaTextButton(
                          label: EmptyCopy.clearFilters,
                          onTap: () => _reload(''),
                        )
                      : null,
                );
              }
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) => SoftRise(
                  delay: (index * 40).ms,
                  child: _QueueTile(
                    item: items[index],
                    onTap: () => _open(items[index]),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _open(VerificationQueueItem item) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (_) => _DetailSheet(api: _api, item: item),
    );
    if (changed == true) _reload();
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.active, required this.onTap});

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Pressable(
      onTap: onTap,
      child: Container(
        // 44px target, like every other chip in the app (this screen missed
        // the touch-target pass: it was 33px tall).
        constraints: const BoxConstraints(minHeight: 44),
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          // primaryFill, not primary: the lit pill carries onBrand text, and
          // dark mode's primary is the light pastel meant for *text* — white on
          // #9B95FF was 2.6:1.
          color: active ? c.primaryFill : c.filterBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: AppTokens.fsSmall,
            fontWeight: FontWeight.w700,
            color: active ? c.onBrand : c.muted,
          ),
        ),
      ),
    );
  }
}

class _QueueTile extends StatelessWidget {
  const _QueueTile({required this.item, required this.onTap});

  final VerificationQueueItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final pending = item.isPending;
    return Pressable(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(15, 13, 13, 13),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: c.borderSoft),
          boxShadow: AppTokens.shadowSm,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: pending ? c.accentSoft : c.surfaceSoft,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                pending ? Icons.how_to_reg_outlined : Icons.badge_outlined,
                size: 20,
                color: pending ? c.accent : c.muted,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.fullName ?? item.email ?? 'Resident #${item.userId}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppTokens.fsSmall,
                      fontWeight: FontWeight.w700,
                      color: c.ink,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (item.purok != null && item.purok!.isNotEmpty) item.purok!,
                      if (item.idType != null && item.idType!.isNotEmpty) item.idType!,
                      if (item.idNumberLast4 != null) '••••${item.idNumberLast4}',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            _StatusPill(label: item.statusLabel, pending: pending),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.pending});

  final String label;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: pending ? c.accentSoft : c.surfaceSoft,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label.isEmpty ? '—' : label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: pending ? c.accent : c.muted,
        ),
      ),
    );
  }
}

class _DetailSheet extends StatefulWidget {
  const _DetailSheet({required this.api, required this.item});

  final StaffVerificationApi api;
  final VerificationQueueItem item;

  @override
  State<_DetailSheet> createState() => _DetailSheetState();
}

class _DetailSheetState extends State<_DetailSheet> {
  late VerificationQueueItem _item = widget.item;
  bool _busy = false;
  String? _error;
  String? _info;

  Future<void> _viewEvidence(String slot, String label) async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final bytes = await widget.api.evidence(_item.id, slot);
      // Every look is already in the audit log server-side; say so, because a
      // reviewer should know their view is recorded.
      final where = await saveBytes(bytes, 'verification-${_item.id}-$slot');
      if (!mounted) return;
      setState(() {
        _busy = false;
        _info = 'Saved $label to $where. This view was written to the audit log.';
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.message;
      });
    }
  }

  Future<void> _decide(String decision) async {
    String reason = '';
    if (_reasonRequired.contains(decision)) {
      final entered = await showDialog<String>(
        context: context,
        builder: (ctx) => _ReasonDialog(decision: decision),
      );
      if (entered == null) return;
      reason = entered;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      final updated =
          await widget.api.decide(_item.id, decision: decision, reason: reason);
      if (!mounted) return;
      setState(() {
        _item = updated;
        _busy = false;
        _info = 'Marked ${updated.statusLabel.toLowerCase()}.';
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.errors.isNotEmpty ? e.errors.values.first : e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 18,
        right: 18,
        top: 16,
        bottom: 18 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Text(
              _item.fullName ?? _item.email ?? 'Resident #${_item.userId}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              [
                _item.statusLabel,
                if (_item.idType != null) _item.idType!,
                'policy v${_item.policyVersion}',
              ].join(' · '),
              style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted),
            ),
            if (_item.decisionReason != null) ...[
              const SizedBox(height: 8),
              Text(
                'Last note: ${_item.decisionReason}',
                style: TextStyle(fontSize: AppTokens.fsMeta, color: c.inkSoft),
              ),
            ],
            const SizedBox(height: 16),
            const Eyebrow('Evidence'),
            const SizedBox(height: 8),
            for (final entry in _item.filled.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(
                      entry.value ? Icons.attach_file_rounded : Icons.block_rounded,
                      size: 17,
                      color: entry.value ? c.primary : c.mutedSoft,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _slotLabel(entry.key),
                        style: TextStyle(fontSize: AppTokens.fsSmall, color: c.ink),
                      ),
                    ),
                    if (entry.value)
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => _viewEvidence(entry.key, _slotLabel(entry.key)),
                        child: const Text('Open'),
                      ),
                  ],
                ),
              ),
            if (_info != null) ...[
              const SizedBox(height: 6),
              Text(_info!,
                  style: TextStyle(fontSize: AppTokens.fsMeta, color: c.green)),
            ],
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(_error!,
                  style: TextStyle(fontSize: AppTokens.fsMeta, color: c.red)),
            ],
            const SizedBox(height: 16),
            if (_item.allowedDecisions.isEmpty)
              Text(
                'No decision is available in this state.',
                style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted),
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final decision in _item.allowedDecisions)
                    FlowButton(
                      label: _decisionLabels[decision] ?? decision,
                      secondary: decision != 'approve',
                      danger: decision == 'reject',
                      onTap: _busy ? null : () => _decide(decision),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  static String _slotLabel(String key) => switch (key) {
        'id_front' => 'ID front',
        'id_back' => 'ID back',
        'selfie' => 'Selfie with ID',
        'proof_of_residency' => 'Proof of residency',
        _ => key,
      };
}

/// The reason a reviewer typed. Required for "ask again" and "reject" — the
/// resident reads it, so an empty box is not an option.
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.decision});

  final String decision;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final asking = widget.decision == 'needs_resubmission';
    return AlertDialog(
      title: Text(asking ? 'Ask for new documents' : 'Reject this submission'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              asking
                  ? 'Tell the resident what to send instead. They will see this.'
                  : 'The resident will see this reason. Be specific and kind.',
              style: TextStyle(
                fontSize: AppTokens.fsMeta,
                color: AppColors.of(context).muted,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _controller,
              maxLines: 3,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'e.g. The ID photo is blurry — retake it in daylight.',
                errorText: _error,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final text = _controller.text.trim();
            if (text.isEmpty) {
              setState(() => _error = 'A reason is required.');
              return;
            }
            Navigator.pop(context, text);
          },
          child: Text(asking ? 'Ask again' : 'Reject'),
        ),
      ],
    );
  }
}

/// Admin policy editor. Reads and writes the same `/api/admin/barangay`
/// document the workflow editor uses; the identity part is its own section so
/// a barangay can change one without touching the other.
class VerificationPolicySection extends StatefulWidget {
  const VerificationPolicySection({
    super.key,
    required this.session,
    this.api,
    this.onReviewQueue,
  });

  final AuthSession session;
  final ApiClient? api;

  /// Present when the signed-in account may review; opens the queue.
  final VoidCallback? onReviewQueue;

  @override
  State<VerificationPolicySection> createState() =>
      _VerificationPolicySectionState();
}

class _VerificationPolicySectionState extends State<VerificationPolicySection> {
  ApiClient get _api => widget.api ?? widget.session.authed();
  bool get _canEdit => widget.session.can('settings.edit');

  bool _loading = true;
  String? _loadError;
  bool _saving = false;
  Map<String, String> _errors = {};
  List<String> _warnings = [];

  String _mode = 'none';
  final _idTypes = TextEditingController();
  String _addressLevel = 'municipality';
  bool _requireBack = false;
  bool _requireSelfie = false;
  bool _requireResidency = false;
  int _retentionDays = 90;
  int _policyVersion = 1;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _idTypes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final res = await _api.get('/api/admin/barangay');
      _apply(Map<String, dynamic>.from(res['data'] as Map));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError =
            e is ApiException ? e.message : 'Could not load the identity policy.';
      });
    }
  }

  void _apply(Map<String, dynamic> data) {
    final policy = Map<String, dynamic>.from((data['verification'] as Map?) ?? {});
    final slots = ((policy['slots'] as List?) ?? const [])
        .map((s) => Map<String, dynamic>.from(s as Map))
        .toList();
    bool slotOn(String key) {
      for (final slot in slots) {
        if (slot['key'] == key) return slot['required'] == true;
      }
      return false;
    }

    setState(() {
      _mode = (policy['mode'] as String?) ?? 'none';
      _idTypes.text = ((policy['accepted_id_types'] as List?) ?? const []).join(', ');
      _addressLevel = (policy['address_match_level'] as String?) ?? 'municipality';
      _requireBack = slotOn('id_back');
      _requireSelfie = slotOn('selfie');
      _requireResidency = slotOn('proof_of_residency');
      _retentionDays = (policy['retention_days'] as int?) ?? 90;
      _policyVersion = (policy['policy_version'] as int?) ?? 1;
      _warnings = [for (final w in (data['warnings'] as List? ?? const [])) '$w'];
      _errors = {};
      _loading = false;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _errors = {};
    });
    try {
      final res = await _api.patch('/api/admin/barangay', {
        'verification_policy': {
          'mode': _mode,
          'accepted_id_types': [
            for (final part in _idTypes.text.split(','))
              if (part.trim().isNotEmpty) part.trim(),
          ],
          'address_match_level': _addressLevel,
          'require_id_back': _requireBack,
          'require_selfie': _requireSelfie,
          'require_proof_of_residency': _requireResidency,
          'retention_days': _retentionDays,
        },
      });
      if (!mounted) return;
      _apply(Map<String, dynamic>.from(res['data'] as Map));
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Identity policy saved.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors = e.errors.isEmpty ? {'policy': e.message} : e.errors;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_loadError != null) {
      return Row(
        children: [
          Expanded(
            child: Text(_loadError!,
                style: TextStyle(fontSize: AppTokens.fsSmall, color: c.muted)),
          ),
          TextButton(onPressed: _load, child: const Text('Retry')),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: SectionHeading(
                title: 'Identity check',
                subtitle: 'What this barangay asks a resident to send.',
              ),
            ),
            if (widget.onReviewQueue != null)
              TextButton(
                onPressed: widget.onReviewQueue,
                child: const Text('Review queue'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Policy v$_policyVersion. Changes apply to new requests only; a '
          'resident already verified stays verified.',
          style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in const {
              'none': 'Not required',
              'all': 'Everyone',
              'selected': 'Selected documents',
            }.entries)
              _FilterChip(
                label: entry.value,
                active: _mode == entry.key,
                onTap: _canEdit ? () => setState(() => _mode = entry.key) : () {},
              ),
          ],
        ),
        if (_errors['mode'] != null || _errors['policy'] != null) ...[
          const SizedBox(height: 8),
          Text(_errors['mode'] ?? _errors['policy']!,
              style: TextStyle(fontSize: AppTokens.fsMeta, color: c.red)),
        ],
        if (_mode != 'none') ...[
          const SizedBox(height: 14),
          _ToggleRow(
            label: 'ID back side',
            value: _requireBack,
            onChanged: _canEdit
                ? (v) => setState(() => _requireBack = v)
                : null,
          ),
          _ToggleRow(
            label: 'Selfie holding the ID',
            value: _requireSelfie,
            onChanged: _canEdit
                ? (v) => setState(() => _requireSelfie = v)
                : null,
          ),
          _ToggleRow(
            label: 'Proof of residency',
            value: _requireResidency,
            onChanged: _canEdit
                ? (v) => setState(() => _requireResidency = v)
                : null,
          ),
          const SizedBox(height: 10),
          Text('Accepted IDs',
              style: TextStyle(
                  fontSize: AppTokens.fsSmall,
                  fontWeight: FontWeight.w700,
                  color: c.inkSoft)),
          const SizedBox(height: 6),
          TextField(
            controller: _idTypes,
            enabled: _canEdit,
            decoration: InputDecoration(
              hintText: 'PhilID, Driver\u2019s License, Postal ID',
              errorText: _errors['accepted_id_types'],
            ),
          ),
          const SizedBox(height: 12),
          Text('Keep evidence for (days)',
              style: TextStyle(
                  fontSize: AppTokens.fsSmall,
                  fontWeight: FontWeight.w700,
                  color: c.inkSoft)),
          const SizedBox(height: 6),
          Row(
            children: [
              SizedBox(
                width: 90,
                child: TextFormField(
                  initialValue: '$_retentionDays',
                  enabled: _canEdit,
                  keyboardType: TextInputType.number,
                  onChanged: (v) =>
                      _retentionDays = int.tryParse(v.trim()) ?? _retentionDays,
                  decoration: InputDecoration(errorText: _errors['retention_days']),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'After this, the files are deleted. The decision and its '
                  'reason stay in the audit log.',
                  style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text('Address must match at: $_addressLevel',
              style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted)),
        ],
        if (_mode == 'selected')
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Choose which document types need a check in the workflow '
              'editor. Until one is chosen, the server will refuse this mode.',
              style: TextStyle(fontSize: AppTokens.fsMeta, color: c.orange),
            ),
          ),
        if (_warnings.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final warning in _warnings)
            Text('⚠ $warning',
                style: TextStyle(fontSize: AppTokens.fsMeta, color: c.orange)),
        ],
        const SizedBox(height: 14),
        FlowButton(
          label: _saving ? 'Saving…' : 'Save identity policy',
          full: true,
          onTap: _canEdit && !_saving ? _save : null,
        ),
        if (!_canEdit)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Your role can review submissions but not change the policy.',
              style: TextStyle(fontSize: AppTokens.fsMeta, color: c.muted),
            ),
          ),
      ],
    );
  }
}

class _ToggleRow extends StatelessWidget {
  const _ToggleRow({required this.label, required this.value, this.onChanged});

  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(label,
                style: TextStyle(fontSize: AppTokens.fsSmall, color: c.ink)),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}