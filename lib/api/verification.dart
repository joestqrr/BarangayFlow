// Identity verification (Phase D).
//
// This file *parses* the policy; it never decides one. The backend owns the
// mode, the accepted ID types, the evidence slots, the allowed state changes
// and the retention period, and `/api/verification/me` hands them to us. If a
// rule is hardcoded here, a barangay would need an app release to change it —
// which is exactly what the plan forbids.
import 'api_client.dart';

/// One upload the current policy asks for ("ID front", "Selfie", ...).
class EvidenceSlot {
  const EvidenceSlot({
    required this.key,
    required this.label,
    required this.required,
    required this.accept,
  });

  final String key;
  final String label;
  final bool required;
  final List<String> accept;

  /// `["image/jpeg", "image/png"]` → `"JPG or PNG"`, for picker hints.
  String get acceptLabel {
    final names = accept.map((mime) {
      final sub = mime.split('/').last.toUpperCase();
      return sub == 'JPEG' ? 'JPG' : sub;
    }).toSet().toList();
    if (names.isEmpty) return 'JPG, PNG or PDF';
    if (names.length == 1) return names.first;
    return '${names.take(names.length - 1).join(', ')} or ${names.last}';
  }

  factory EvidenceSlot.fromJson(Map<String, dynamic> json) => EvidenceSlot(
        key: json['key'] as String,
        label: (json['label'] as String?) ?? json['key'] as String,
        required: json['required'] != false,
        accept: List<String>.from((json['accept'] as List?) ?? const []),
      );
}

/// The resident-visible half of a barangay's policy.
class VerificationPolicy {
  const VerificationPolicy({
    required this.mode,
    required this.modeLabel,
    required this.acceptedIdTypes,
    required this.addressMatchLevel,
    required this.slots,
    required this.retentionDays,
    required this.policyVersion,
  });

  final String mode;
  final String modeLabel;
  final List<String> acceptedIdTypes;
  final String addressMatchLevel;
  final List<EvidenceSlot> slots;
  final int? retentionDays;
  final int policyVersion;

  bool get collectsEvidence => mode != 'none';

  factory VerificationPolicy.fromJson(Map<String, dynamic> json) =>
      VerificationPolicy(
        mode: (json['mode'] as String?) ?? 'none',
        modeLabel: (json['mode_label'] as String?) ?? '',
        acceptedIdTypes:
            List<String>.from((json['accepted_id_types'] as List?) ?? const []),
        addressMatchLevel: (json['address_match_level'] as String?) ?? '',
        slots: ((json['slots'] as List?) ?? const [])
            .map((s) => EvidenceSlot.fromJson(Map<String, dynamic>.from(s as Map)))
            .toList(),
        retentionDays: json['retention_days'] as int?,
        policyVersion: (json['policy_version'] as int?) ?? 1,
      );
}

/// The ID the resident already supplied during registration.
///
/// The identity check still needs a photo, but the type and last four digits
/// are carried over so the form does not look like it lost them.
class RegisteredId {
  const RegisteredId({
    required this.type,
    required this.typeKey,
    required this.last4,
    required this.acceptedType,
  });

  final String type;
  final String? typeKey;
  final String? last4;

  /// The matching entry in `policy.acceptedIdTypes`, when the policy accepts
  /// the same card the resident registered with.
  final String? acceptedType;

  factory RegisteredId.fromJson(Map<String, dynamic> json) => RegisteredId(
        type: (json['type'] as String?) ?? '',
        typeKey: json['type_key'] as String?,
        last4: json['last4'] as String?,
        acceptedType: json['accepted_type'] as String?,
      );
}

/// `GET /api/verification/me`.
class VerificationSummary {
  const VerificationSummary({
    required this.status,
    required this.label,
    required this.verified,
    required this.required,
    required this.nextAction,
    required this.reason,
    required this.submittedAt,
    required this.reviewedAt,
    required this.slots,
    required this.filled,
    required this.policy,
    this.registeredId,
    this.warnings = const [],
  });

  final String status;
  final String label;
  final bool verified;

  /// True when this barangay asks for a check at all — a resident in a barangay
  /// with `mode: none` is *not* verified and is still allowed to file.
  final bool required;

  /// `none`, `submit` or `wait`. Travels from the server so the button copy
  /// and the gate agree by construction.
  final String nextAction;
  final String? reason;
  final DateTime? submittedAt;
  final DateTime? reviewedAt;
  final List<EvidenceSlot> slots;

  /// Slot key → whether evidence exists for it (staff-safe: no file names).
  final Map<String, bool> filled;
  final VerificationPolicy policy;
  final RegisteredId? registeredId;
  final List<String> warnings;

  bool get needsSubmission => nextAction == 'submit';
  bool get awaitingReview => nextAction == 'wait';

  /// The one predicate the rest of the app asks: may this account file a new
  /// request? Mirrors `services/verification.gate_allows`.
  bool get blocksRequests => required && !verified;

  factory VerificationSummary.fromJson(Map<String, dynamic> json) {
    final rawPolicy = json['policy'];
    return VerificationSummary(
      status: (json['status'] as String?) ?? 'not_required',
      label: (json['label'] as String?) ?? '',
      verified: json['verified'] == true,
      required: json['required'] == true,
      nextAction: (json['next_action'] as String?) ?? 'none',
      reason: json['reason'] as String?,
      submittedAt: _parseDate(json['submitted_at']),
      reviewedAt: _parseDate(json['reviewed_at']),
      slots: ((json['slots'] as List?) ?? const [])
          .map((s) => EvidenceSlot.fromJson(Map<String, dynamic>.from(s as Map)))
          .toList(),
      filled: ((json['filled'] as Map?) ?? const {})
          .map((k, v) => MapEntry('$k', v == true)),
      registeredId: json['registered_id'] is Map
          ? RegisteredId.fromJson(
              Map<String, dynamic>.from(json['registered_id'] as Map))
          : null,
      policy: rawPolicy is Map
          ? VerificationPolicy.fromJson(Map<String, dynamic>.from(rawPolicy))
          : const VerificationPolicy(
              mode: 'none',
              modeLabel: '',
              acceptedIdTypes: [],
              addressMatchLevel: '',
              slots: [],
              retentionDays: null,
              policyVersion: 1,
            ),
      warnings: List<String>.from((json['warnings'] as List?) ?? const []),
    );
  }
}

DateTime? _parseDate(dynamic value) =>
    value is String ? DateTime.tryParse(value) : null;

/// Resident calls: status, submit, resubmit.
class VerificationApi {
  VerificationApi(this._api);

  final ApiClient _api;

  Future<VerificationSummary> load() async {
    final body = await _api.get('/api/verification/me') as Map<String, dynamic>;
    return _summary(body);
  }

  /// [files] is keyed by slot key; every slot the policy requires must be
  /// present or the server answers 422 with a per-slot message.
  Future<VerificationSummary> submit({
    required String idType,
    String? idNumber,
    required Map<String, UploadPart> files,
    bool resubmit = false,
  }) async {
    final body = await _api.uploadMany(
      resubmit ? '/api/verification/resubmissions' : '/api/verification/submissions',
      files.values.toList(),
      fields: {
        'id_type': idType,
        if (idNumber != null && idNumber.trim().isNotEmpty)
          'id_number': idNumber.trim(),
      },
    ) as Map<String, dynamic>;
    return _summary(body);
  }

  VerificationSummary _summary(Map<String, dynamic> body) {
    final data = Map<String, dynamic>.from(body['data'] as Map);
    return VerificationSummary.fromJson(data);
  }
}

/// One row of the staff review queue.
class VerificationQueueItem {
  const VerificationQueueItem({
    required this.id,
    required this.userId,
    required this.email,
    required this.fullName,
    required this.purok,
    required this.status,
    required this.statusLabel,
    required this.idType,
    required this.idNumberLast4,
    required this.policyVersion,
    required this.submittedAt,
    required this.reviewedAt,
    required this.decisionReason,
    required this.filled,
    required this.allowedDecisions,
  });

  final int id;
  final int userId;
  final String? email;
  final String? fullName;
  final String? purok;
  final String status;
  final String statusLabel;
  final String? idType;
  final String? idNumberLast4;
  final int policyVersion;
  final DateTime? submittedAt;
  final DateTime? reviewedAt;
  final String? decisionReason;
  final Map<String, bool> filled;

  /// Server-computed: `approve`, `needs_resubmission`, `reject` — only the ones
  /// the state machine allows right now.
  final List<String> allowedDecisions;

  bool get isPending => status == 'pending_review';

  factory VerificationQueueItem.fromJson(Map<String, dynamic> json) =>
      VerificationQueueItem(
        id: json['id'] as int,
        userId: json['user_id'] as int,
        email: json['email'] as String?,
        fullName: json['full_name'] as String?,
        purok: json['purok'] as String?,
        status: (json['status'] as String?) ?? '',
        statusLabel: (json['status_label'] as String?) ?? '',
        idType: json['id_type'] as String?,
        idNumberLast4: json['id_number_last4'] as String?,
        policyVersion: (json['policy_version'] as int?) ?? 1,
        submittedAt: _parseDate(json['submitted_at']),
        reviewedAt: _parseDate(json['reviewed_at']),
        decisionReason: json['decision_reason'] as String?,
        filled: ((json['filled'] as Map?) ?? const {})
            .map((k, v) => MapEntry('$k', v == true)),
        allowedDecisions:
            List<String>.from((json['allowed_decisions'] as List?) ?? const []),
      );
}

/// Staff calls. Permission is enforced by the server (`verifications.review`);
/// the app hides the entry point, it does not protect the data.
class StaffVerificationApi {
  StaffVerificationApi(this._api);

  final ApiClient _api;

  Future<List<VerificationQueueItem>> queue({String? status}) async {
    final body = await _api.get('/api/staff/verifications',
        query: {if (status != null && status.isNotEmpty) 'status': status})
        as Map<String, dynamic>;
    final data = Map<String, dynamic>.from(body['data'] as Map);
    return ((data['verifications'] as List?) ?? const [])
        .map((v) => VerificationQueueItem.fromJson(Map<String, dynamic>.from(v as Map)))
        .toList();
  }

  Future<VerificationQueueItem> detail(int id) async {
    final body =
        await _api.get('/api/staff/verifications/$id') as Map<String, dynamic>;
    return VerificationQueueItem.fromJson(
        Map<String, dynamic>.from(body['data'] as Map));
  }

  /// Evidence bytes; the server writes `verification.evidence_viewed` before
  /// it answers, so every look is in the audit log.
  Future<List<int>> evidence(int id, String slot) =>
      _api.downloadBytes('/api/staff/verifications/$id/evidence/$slot');

  Future<VerificationQueueItem> decide(
    int id, {
    required String decision,
    String? reason,
  }) async {
    final body = await _api.patch('/api/staff/verifications/$id', {
      'decision': decision,
      if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
    }) as Map<String, dynamic>;
    return VerificationQueueItem.fromJson(
        Map<String, dynamic>.from(body['data'] as Map));
  }
}