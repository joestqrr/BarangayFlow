// A document request captured on the device while the API is unreachable.
//
// Drafts are the offline outbox's unit of work. They are never sent to the
// server as-is: the sync worker POSTs them with a stable `client_token`, so a
// retry after a lost response returns the already-created request instead of
// duplicating it.
import 'dart:math';

/// Whether a draft is still waiting for a connection, or the server refused
/// it (validation, inactive document type) and needs the resident's attention.
enum DraftState { queued, failed }

class RequestDraft {
  const RequestDraft({
    required this.id,
    required this.userId,
    required this.docId,
    required this.docName,
    required this.purpose,
    required this.createdAt,
    this.requestType,
    this.formData = const {},
    this.state = DraftState.queued,
    this.error,
  });

  /// Local-only id. Also the basis of [clientToken], so the same draft always
  /// replays under the same idempotency key.
  final String id;
  final int userId;
  final int docId;
  final String docName;
  final String purpose;
  final String? requestType;

  /// Answers to the published version's form fields, keyed by schema field
  /// key. Empty for a type whose schema asks nothing extra (Phase A shape).
  final Map<String, dynamic> formData;
  final DateTime createdAt;
  final DraftState state;

  /// Why the server refused this draft. Cleared when it is re-queued.
  final String? error;

  /// Idempotency key sent with every sync attempt for this draft.
  String get clientToken => 'draft-$id';

  /// Short human-readable placeholder. Deliberately *not* a BF- reference —
  /// nothing exists on the server yet, and pretending otherwise would make a
  /// draft look like a received request.
  String get localRef => 'DRAFT-${id.substring(0, 6).toUpperCase()}';

  /// Chip label shown where a server request would show its status.
  String get statusLabel =>
      state == DraftState.queued ? 'Waiting for internet' : 'Not sent';

  Map<String, dynamic> toRequestJson() => {
        'document_type_id': docId,
        'purpose': purpose,
        if (requestType != null && requestType!.isNotEmpty)
          'request_type': requestType,
        if (formData.isNotEmpty) 'form_data': formData,
        'client_token': clientToken,
      };

  RequestDraft copyWith({DraftState? state, String? error, bool clearError = false}) {
    return RequestDraft(
      id: id,
      userId: userId,
      docId: docId,
      docName: docName,
      purpose: purpose,
      requestType: requestType,
      formData: formData,
      createdAt: createdAt,
      state: state ?? this.state,
      error: clearError ? null : (error ?? this.error),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'user_id': userId,
        'doc_id': docId,
        'doc_name': docName,
        'purpose': purpose,
        'request_type': requestType,
        'form_data': formData,
        'created_at': createdAt.toIso8601String(),
        'state': state.name,
        'error': error,
      };

  /// Tolerates records written by an older build: unknown states fall back to
  /// queued rather than dropping the resident's saved request.
  factory RequestDraft.fromJson(Map<String, dynamic> json) {
    final stateName = '${json['state'] ?? 'queued'}';
    final rawType = json['request_type'];
    final rawError = json['error'];
    final rawForm = json['form_data'];
    final formData = <String, dynamic>{};
    if (rawForm is Map) {
      rawForm.forEach((k, v) {
        final key = '$k';
        if (key.isNotEmpty) formData[key] = v;
      });
    }
    return RequestDraft(
      id: '${json['id'] ?? ''}',
      userId: (json['user_id'] as num?)?.toInt() ?? 0,
      docId: (json['doc_id'] as num?)?.toInt() ?? 0,
      docName: '${json['doc_name'] ?? 'Document'}',
      purpose: '${json['purpose'] ?? ''}',
      requestType:
          rawType is String && rawType.trim().isNotEmpty ? rawType : null,
      formData: formData,
      createdAt:
          DateTime.tryParse('${json['created_at'] ?? ''}') ?? DateTime.now(),
      state: stateName == DraftState.failed.name
          ? DraftState.failed
          : DraftState.queued,
      error: rawError is String && rawError.trim().isNotEmpty ? rawError : null,
    );
  }

  /// 20 hex chars, generated with a secure RNG. No uuid package needed.
  static String newId() {
    final rand = Random.secure();
    final buffer = StringBuffer();
    for (var i = 0; i < 20; i++) {
      buffer.write(rand.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }
}
