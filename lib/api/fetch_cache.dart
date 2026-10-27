// Cached in-flight/completed futures, keyed by a string the caller builds
// from what it is fetching (e.g. `/api/requests?page=1`).
//
// Pages fetch in initState and render a ShimmerCard while pending, so every
// navigation re-mounts into the skeleton even for data the user just saw.
// Returning a cached future lets a revisited page mount straight into its
// content, which keeps the skeleton from showing up mid-transition.
//
// Callers that change data (status transitions, uploads, profile edits)
// must invalidate the affected keys — see [fetch]'s doc comment.
import 'dart:async';

import 'package:flutter/foundation.dart';

import 'offline_cache.dart';

final Map<String, Future<dynamic>> _cache = {};

/// Clears every cached entry. Use on sign-out so one account's data can
/// never leak into the next session.
void clearApiCache() {
  _cache.clear();
}

/// Drops the entries whose key starts with [prefix] — e.g. `/api/requests`
/// to invalidate a whole resource (all pages, filters, and statuses).
void invalidateApiCache(String prefix) {
  for (final key in _cache.keys.toList()) {
    if (key.startsWith(prefix)) _cache.remove(key);
  }
}

/// Returns the cached future for [key], or runs [load] and caches it.
///
/// Only successful results stay cached: a failed request is dropped so the
/// page can retry instead of being stuck on one error forever.
Future<T> fetch<T>(String key, Future<T> Function() load) {
  final hit = _cache[key];
  if (hit is Future<T>) return hit;
  final future = load();
  _cache[key] = future;
  // Only successful results stay cached: a failed request is dropped so
  // the page can retry instead of being stuck on one error forever.
  future.then(
    (_) {},
    onError: (Object _) {
      if (identical(_cache[key], future)) _cache.remove(key);
    },
  );
  return future;
}

/// Like [fetch], but the first successful answer is also written to disk and
/// served back when the network is unavailable.
///
/// Only use this for reference data that changes rarely (the document
/// catalog). Request lists must stay live: showing a stale status chip as if
/// it were current is worse than an honest offline message.
Future<T> fetchPersisted<T>(String key, Future<T> Function() load) async {
  final hit = _cache[key];
  if (hit is Future<T>) return hit;

  final future = load();
  _cache[key] = future;
  try {
    final value = await future;
    unawaited(writeSnapshot(key, value));
    return value;
  } catch (_) {
    if (identical(_cache[key], future)) _cache.remove(key);
    final snapshot = await readSnapshot(key);
    if (snapshot != null) return snapshot as T;
    rethrow;
  }
}

/// Debugging aid: how many entries are parked in the cache.
@visibleForTesting
int apiCacheLength() => _cache.length;

/// Deep equality for decoded JSON payloads — nested maps, lists, scalars.
///
/// Lets a live poll tell an unchanged server answer from a real change, so
/// an idle screen isn't rebuilt (and re-animated) every few seconds.
bool jsonEquals(Object? a, Object? b) {
  if (a is Map) {
    return b is Map &&
        a.length == b.length &&
        a.keys.every((k) => b.containsKey(k) && jsonEquals(a[k], b[k]));
  }
  if (a is List) {
    return b is List &&
        a.length == b.length &&
        !a.indexed.any((e) => !jsonEquals(e.$2, b[e.$1]));
  }
  return a == b;
}
