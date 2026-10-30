// Auth session: JWT + user profile, persisted with SharedPreferences.
// Works on mobile and web (Phase 6 resident auth; staff follows in Phase 7).
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'fetch_cache.dart';

class AuthSession extends ChangeNotifier {
  AuthSession({ApiClient? api}) : _baseUrl = api?.baseUrl;

  final String? _baseUrl;
  String? _token;
  Map<String, dynamic>? _user;
  bool _loaded = false;

  String? get token => _token;
  Map<String, dynamic>? get user => _user;
  bool get isSignedIn => _token != null;
  bool get loaded => _loaded;
  String get role => _user?['role'] as String? ?? '';

  /// The signed-in account's barangay (null for a platform `super_admin`).
  Map<String, dynamic>? get barangay =>
      _user?['barangay'] as Map<String, dynamic>?;

  String? get barangayName => barangay?['name'] as String?;

  /// Server-granted permissions. Used only to decide what to show;
  /// the API re-checks every one of them.
  List<String> get permissions {
    final raw = _user?['permissions'];
    if (raw is List) return raw.whereType<String>().toList();
    return const [];
  }

  bool can(String permission) => permissions.contains(permission);

  Map<String, dynamic>? get profile =>
      _user?['profile'] as Map<String, dynamic>?;

  String get displayName {
    final name = profile?['full_name'] as String?;
    if (name != null && name.isNotEmpty) return name.split(' ').first;
    return 'Resident';
  }

  ApiClient authed() =>
      ApiClient(baseUrl: _baseUrl, tokenReader: () => _token);

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _token = prefs.getString('bf_token');
      final raw = prefs.getString('bf_user');
      if (_token != null && raw != null) {
        try {
          _user = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        } catch (_) {
          _token = null;
          _user = null;
        }
      } else {
        _token = null;
        _user = null;
      }
    } catch (_) {
      // Offline/test boot without storage plugin: stay signed out.
      _token = null;
      _user = null;
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    if (_token == null) {
      await prefs.remove('bf_token');
      await prefs.remove('bf_user');
    } else {
      await prefs.setString('bf_token', _token!);
      await prefs.setString('bf_user', jsonEncode(_user ?? {}));
    }
  }

  Future<void> signIn(String email, String password) async {
    final body = await authed().post('/api/auth/login', {
      'email': email,
      'password': password,
    });
    await _applyAuthPayload(body);
  }

  Future<void> register({
    required String email,
    required String password,
    required String fullName,
    required String address,
    required int barangayId,
    String? contactNumber,
    String? purok,
    String? birthdate,
    String? consentVersion,
  }) async {
    final body = await authed().post('/api/auth/register', {
      'email': email,
      'password': password,
      'full_name': fullName,
      'address': address,
      // Phase A: a resident always registers into one barangay.
      'barangay_id': barangayId,
      if (contactNumber != null && contactNumber.isNotEmpty)
        'contact_number': contactNumber,
      // Phase D: optional profile hints + the consent that was actually shown.
      if (purok != null && purok.isNotEmpty) 'purok': purok,
      if (birthdate != null && birthdate.isNotEmpty) 'birthdate': birthdate,
      if (consentVersion != null && consentVersion.isNotEmpty)
        'consent_version': consentVersion,
    });
    await _applyAuthPayload(body);
  }

  Future<void> refreshMe() async {
    final body = await authed().get('/api/auth/me');
    _user = Map<String, dynamic>.from(body['data'] as Map);
    await _persist();
    notifyListeners();
  }

  Future<void> updateProfile(Map<String, dynamic> fields) async {
    final body = await authed().put('/api/auth/me', fields);
    _user = Map<String, dynamic>.from(body['data'] as Map);
    await _persist();
    notifyListeners();
  }

  Future<void> signOut() async {
    _token = null;
    _user = null;
    // Drop every cached response so the next account on this device can
    // never see the previous account's data.
    clearApiCache();
    await _persist();
    notifyListeners();
  }

  Future<void> _applyAuthPayload(dynamic body) async {
    final data = Map<String, dynamic>.from(body['data'] as Map);
    _token = data['token'] as String;
    _user = Map<String, dynamic>.from(data['user'] as Map);
    await _persist();
    notifyListeners();
  }
}
