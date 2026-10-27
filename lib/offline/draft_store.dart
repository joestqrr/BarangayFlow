// Persistence for offline request drafts.
//
// SharedPreferences is deliberate: drafts are a handful of small JSON records,
// not file bytes. Keeping the outbox in the same storage the auth session
// already uses means no new platform plugin is needed on mobile, desktop, or
// web. Every read is defensive — a corrupt entry must never stop the app from
// booting or wipe the rest of the queue.
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'request_draft.dart';

class DraftStore {
  static const _key = 'bf_request_drafts';

  Future<List<RequestDraft>> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final drafts = <RequestDraft>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        try {
          final draft = RequestDraft.fromJson(Map<String, dynamic>.from(entry));
          // A record without an id can never be synced or deleted.
          if (draft.id.isNotEmpty && draft.userId > 0) drafts.add(draft);
        } catch (_) {
          // Skip one broken record, keep the rest of the queue.
        }
      }
      return drafts;
    } catch (_) {
      // Storage unavailable (tests/desktop without the plugin): start empty.
      return const [];
    }
  }

  Future<void> save(List<RequestDraft> drafts) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        jsonEncode(drafts.map((d) => d.toJson()).toList()),
      );
    } catch (_) {
      // The in-memory queue still works for this session.
    }
  }
}
