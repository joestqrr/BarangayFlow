// Phase C: one parsed view of a barangay's request workflow.
//
// Canonical status *keys* never change — they are what the API stores, filters
// and returns. What a barangay may change is the label a human reads, whether
// cancellation exists, which transitions are enabled, and which moves require
// a remark.
//
// Widgets must never invent a status string: they either read a label from a
// request payload (`status_label`), from this config, or fall back to the
// canonical key. Filter *values* sent to the API always stay canonical.
import 'dart:collection';

/// The eight canonical statuses, in pipeline order. Fixed by the backend.
const List<String> canonicalStatuses = [
  'Submitted',
  'Under Review',
  'Needs Correction',
  'Processing',
  'Ready for Pickup',
  'Completed',
  'Rejected',
  'Cancelled',
];

/// Statuses that end the lifecycle.
const Set<String> terminalStatuses = {'Completed', 'Rejected', 'Cancelled'};

/// Canonical transition map. Only a fallback for payloads that predate Phase C
/// (an old cached response); the server is the authority on what is allowed.
const Map<String, List<String>> canonicalTransitions = {
  'Submitted': ['Under Review', 'Cancelled'],
  'Under Review': ['Needs Correction', 'Processing', 'Rejected'],
  'Needs Correction': ['Under Review', 'Cancelled'],
  'Processing': ['Ready for Pickup', 'Needs Correction'],
  'Ready for Pickup': ['Completed', 'Needs Correction'],
  'Completed': <String>[],
  'Rejected': <String>[],
  'Cancelled': <String>[],
};

/// One step the server says is available from the current status.
class WorkflowTransition {
  const WorkflowTransition({
    required this.status,
    required this.label,
    required this.requiresRemarks,
  });

  /// Canonical key to send back to the API.
  final String status;

  /// What to print on the button.
  final String label;

  /// True when the server will refuse the move without a remark.
  final bool requiresRemarks;

  static WorkflowTransition? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final status = raw['status'];
    if (status is! String || status.isEmpty) return null;
    final label = raw['label'];
    return WorkflowTransition(
      status: status,
      label: (label is String && label.trim().isNotEmpty) ? label.trim() : status,
      requiresRemarks: raw['requires_remarks'] == true,
    );
  }
}

/// A barangay's workflow configuration, parsed once per payload.
class WorkflowConfig {
  WorkflowConfig({
    Map<String, String>? labels,
    this.cancellationEnabled = true,
    Set<String>? disabled,
    Map<String, bool>? requiredRemarks,
    Map<String, List<WorkflowTransition>>? transitions,
  })  : labels = Map.unmodifiable({
          for (final s in canonicalStatuses) s: s,
          ...?labels,
        }),
        _disabled = Set.unmodifiable(disabled ?? const <String>{}),
        _requiredRemarks = Map.unmodifiable(requiredRemarks ?? const {}),
        _transitions = transitions == null
            ? null
            : Map.unmodifiable({
                for (final entry in transitions.entries)
                  entry.key: List<WorkflowTransition>.unmodifiable(entry.value),
              });

  /// Labels for every canonical status (identity labels where unset).
  final Map<String, String> labels;
  final bool cancellationEnabled;
  final Set<String> _disabled;

  /// Enabled targets per source status, when the server sent the pair list.
  final Map<String, List<WorkflowTransition>>? _transitions;
  final Map<String, bool> _requiredRemarks;

  /// The unconfigured lifecycle: canonical labels, everything enabled.
  factory WorkflowConfig.identity() => WorkflowConfig();

  /// Parses `GET /api/admin/barangay`'s `workflow` object.
  ///
  /// Tolerant on purpose: a missing or malformed field degrades to the
  /// identity config rather than throwing in a settings screen.
  factory WorkflowConfig.fromJson(Map<String, dynamic>? json) {
    if (json == null) return WorkflowConfig.identity();
    final labels = <String, String>{};
    final rawLabels = json['status_labels'];
    if (rawLabels is Map) {
      rawLabels.forEach((key, value) {
        if (key is String && value is String && value.trim().isNotEmpty) {
          labels[key] = value.trim();
        }
      });
    }
    final remarks = <String, bool>{};
    final rawRemarks = json['required_remarks'];
    if (rawRemarks is Map) {
      rawRemarks.forEach((key, value) {
        if (key is String && value is bool) remarks[key] = value;
      });
    }
    final disabled = <String>{};
    final rawDisabled = json['disabled_transitions'];
    if (rawDisabled is List) {
      for (final pair in rawDisabled) {
        if (pair is List && pair.length == 2) {
          disabled.add('${pair[0]}|${pair[1]}');
        }
      }
    }
    Map<String, List<WorkflowTransition>>? transitions;
    final rawPairs = json['pairs'];
    if (rawPairs is List) {
      transitions = {};
      for (final entry in rawPairs) {
        if (entry is! Map || entry['enabled'] != true) continue;
        final from = '${entry['from']}';
        final to = '${entry['to']}';
        transitions.putIfAbsent(from, () => []).add(WorkflowTransition(
          status: to,
          label: '${entry['label_to'] ?? to}',
          requiresRemarks: remarks[to] == true,
        ));
      }
    }
    return WorkflowConfig(
      labels: labels,
      cancellationEnabled: json['cancellation_enabled'] != false,
      disabled: disabled,
      requiredRemarks: remarks,
      transitions: transitions,
    );
  }

  /// Display label for a canonical key.
  String label(String? status) {
    if (status == null || status.isEmpty) return '';
    final value = labels[status];
    return (value == null || value.isEmpty) ? status : value;
  }

  /// Whether the server would accept `from -> to`.
  bool canTransition(String from, String to) {
    final transitions = _transitions;
    if (transitions != null) {
      return (transitions[from] ?? const <WorkflowTransition>[])
          .any((p) => p.status == to);
    }
    if (!(canonicalTransitions[from] ?? const []).contains(to)) return false;
    if (to == 'Cancelled' && !cancellationEnabled) return false;
    return !_disabled.contains('$from|$to');
  }

  /// Enabled next steps from [from], in the server's canonical order.
  List<WorkflowTransition> transitionsFrom(String from) {
    final transitions = _transitions;
    if (transitions != null) {
      return List<WorkflowTransition>.from(
          transitions[from] ?? const <WorkflowTransition>[]);
    }
    return [
      for (final target in canonicalTransitions[from] ?? const <String>[])
        if (canTransition(from, target))
          WorkflowTransition(
            status: target,
            label: label(target),
            requiresRemarks: requiresRemarks(target),
          ),
    ];
  }

  /// True when a move into [status] needs a remark.
  bool requiresRemarks(String status) {
    if (status == 'Needs Correction' || status == 'Rejected') return true;
    return _requiredRemarks[status] == true;
  }

  /// Raw `[from, to]` pairs, for the settings grid.
  List<List<String>> get disabledPairs => [
        for (final entry in _disabled)
          if (entry.split('|').length == 2) entry.split('|'),
      ];
}

/// Labels gathered from API payloads, for lists and chips.
///
/// A request carries `status_label` for its own status only, so a queue page
/// learns labels from the rows it has seen and falls back to the canonical key
/// for a status that has not appeared yet.
class StatusLabels {
  StatusLabels([Map<String, String>? byStatus])
      : _byStatus = Map.unmodifiable(byStatus ?? const {});

  factory StatusLabels.fromItems(Iterable<Map<String, dynamic>> items) {
    final map = <String, String>{};
    for (final item in items) {
      final status = item['status'];
      final label = item['status_label'];
      if (status is String && label is String && label.trim().isNotEmpty) {
        map[status] = label.trim();
      }
    }
    return StatusLabels(map);
  }

  /// The label the server sent with this request, else its canonical key.
  factory StatusLabels.fromRequest(Map<String, dynamic>? req) {
    final status = req?['status'];
    final label = req?['status_label'];
    if (status is String && label is String && label.trim().isNotEmpty) {
      return StatusLabels({status: label.trim()});
    }
    return StatusLabels();
  }

  factory StatusLabels.of(WorkflowConfig config) =>
      StatusLabels(Map<String, String>.from(config.labels));

  final Map<String, String> _byStatus;

  /// Merges another source without overriding what is already known.
  StatusLabels mergedWith(StatusLabels other) {
    final map = <String, String>{...other._byStatus, ..._byStatus};
    return StatusLabels(map);
  }

  String label(String? status) {
    if (status == null || status.isEmpty) return '';
    final value = _byStatus[status];
    return (value == null || value.isEmpty) ? status : value;
  }

  Map<String, String> get asMap => UnmodifiableMapView(_byStatus);
}

/// The label for a request map, preferring the server's wording.
String statusLabelOf(Map<String, dynamic>? req) {
  final label = req?['status_label'];
  if (label is String && label.trim().isNotEmpty) return label.trim();
  return '${req?['status'] ?? ''}';
}

/// True when the payload's `allowed_transitions` lists [target].
///
/// A cached payload from before Phase C has no such list; for that case only,
/// fall back to the canonical map so an offline screen does not hide every
/// action. The server still refuses anything it does not allow.
bool allowsTransition(Map<String, dynamic>? req, String target) {
  final raw = req?['allowed_transitions'];
  if (raw is List) {
    for (final entry in raw) {
      if (entry is Map && entry['status'] == target) return true;
    }
    return false;
  }
  final status = '${req?['status'] ?? ''}';
  return (canonicalTransitions[status] ?? const <String>[]).contains(target);
}
