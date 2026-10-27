// Last-known-good snapshots of read-only reference data.
//
// Only the document catalog is persisted: an offline resident needs it to
// start a request, and it changes rarely. Request lists and statuses are
// deliberately *not* cached to disk — a stale "Submitted" chip on a request
// that staff already processed would be worse than an honest offline state.
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'api_config.dart';

String _storageKey(String key) => 'bf_snapshot_${resolvedApiBaseUrl}_$key';

/// Returns the last saved JSON payload for [key], or null when this device
/// has never seen it (or storage is unavailable).
Future<dynamic> readSnapshot(String key) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey(key));
    if (raw == null || raw.isEmpty) return null;
    return jsonDecode(raw);
  } catch (_) {
    return null;
  }
}

/// Saves a successful response so the next offline boot can still render it.
Future<void> writeSnapshot(String key, Object? body) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey(key), jsonEncode(body));
  } catch (_) {
    // Persistence is best-effort; the live response already rendered.
  }
}

/// Looks a document type up in the cached catalog. Used by the Requirements
/// and Request form screens when their own detail call fails offline: the
/// catalog has name/description/notes, and the requirements list falls back
/// to the screen's built-in checklist.
Future<Map<String, dynamic>?> cachedDocumentType(int docId) async {
  final body = await readSnapshot('/api/document-types');
  if (body is! Map) return null;
  final data = body['data'];
  if (data is! List) return null;
  for (final entry in data) {
    if (entry is Map && (entry['id'] as num?)?.toInt() == docId) {
      return Map<String, dynamic>.from(entry);
    }
  }
  return null;
}
