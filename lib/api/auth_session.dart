// Auth session: JWT + user profile, persisted with SharedPreferences.
// Works on mobile and web (Phase 6 resident auth; staff follows in Phase 7).
//
// IT 107 adds the secure `/api/secure/*` flow: registration/login challenges,
// OTP verification, password recovery and a per-session CSRF token. The
// legacy `signIn`/`register` methods stay for the original product tests and
// are not used by the secure screens.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'fetch_cache.dart';
import 'secure_auth.dart';

class AuthSession extends ChangeNotifier {
  AuthSession({ApiClient? api}) : _baseUrl = api?.baseUrl;

  final String? _baseUrl;
  String? _token;
  String? _csrfToken;
  Map<String, dynamic>? _user;
  bool _loaded = false;

  /// From the server's seeded idle timeout (8 minutes for this student).
  int idleTimeoutMinutes = 8;

  String? get token => _token;
  String? get csrfToken => _csrfToken;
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

  ApiClient authed() => ApiClient(
        baseUrl: _baseUrl,
        tokenReader: () => _token,
        csrfReader: () => _csrfToken,
      );

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _token = prefs.getString('bf_token');
      _csrfToken = prefs.getString('bf_csrf');
      final raw = prefs.getString('bf_user');
      if (_token != null && raw != null) {
        try {
          _user = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        } catch (_) {
          _token = null;
          _csrfToken = null;
          _user = null;
        }
      } else {
        _token = null;
        _csrfToken = null;
        _user = null;
      }
    } catch (_) {
      // Offline/test boot without storage plugin: stay signed out.
      _token = null;
      _csrfToken = null;
      _user = null;
    }
    _loaded = true;
    notifyListeners();
    if (_token != null) unawaited(_refreshSessionQuietly());
  }

  Future<void> _refreshSessionQuietly() async {
    try {
      await refreshSession();
    } on ApiException catch (e) {
      // Only an expired/revoked session signs the user out. A network error
      // leaves the cached session alone so offline screens can still open.
      if (e.status == 401) await signOut();
    } catch (_) {
      // ignore
    }
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    if (_token == null) {
      await prefs.remove('bf_token');
      await prefs.remove('bf_user');
      await prefs.remove('bf_csrf');
    } else {
      await prefs.setString('bf_token', _token!);
      await prefs.setString('bf_user', jsonEncode(_user ?? {}));
      if (_csrfToken == null) {
        await prefs.remove('bf_csrf');
      } else {
        await prefs.setString('bf_csrf', _csrfToken!);
      }
    }
  }

  // -------------------------------------------------------------------------
  // Legacy flow (original product tests; disabled by IT107_ENFORCE=1)
  // -------------------------------------------------------------------------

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

  // -------------------------------------------------------------------------
  // IT 107 secure flow
  // -------------------------------------------------------------------------

  Future<SecureConfig> fetchSecureConfig() async {
    final body = await authed().get('/api/secure/config');
    return SecureConfig.fromJson(Map<String, dynamic>.from(body['data'] as Map));
  }

  Future<Map<String, dynamic>> fetchPrivacyNotice() async {
    final body = await authed().get('/api/secure/privacy');
    return Map<String, dynamic>.from(body['data'] as Map);
  }

  Future<({bool available, String message})> checkUsername(String username) async {
    final body = await authed().get(
      '/api/secure/username-available',
      query: {'username': username},
    );
    final data = Map<String, dynamic>.from(body['data'] as Map);
    return (
      available: data['available'] as bool? ?? false,
      message: data['message'] as String? ?? '',
    );
  }

  Future<OtpChallenge> startRegistration(Map<String, dynamic> payload) async {
    final body = await authed().post('/api/secure/register', payload);
    final data = Map<String, dynamic>.from(body['data'] as Map);
    return OtpChallenge.fromJson(data);
  }

  Future<void> verifyRegistrationOtp(String challenge, String code) async {
    final body = await authed().post('/api/secure/verify-otp', {
      'challenge': challenge,
      'code': code,
    });
    await _applyAuthPayload(body);
  }

  Future<OtpChallenge> startLogin(
    String username,
    String password,
    String? captchaToken,
  ) async {
    final body = await authed().post('/api/secure/login', {
      'username': username,
      'password': password,
      if (captchaToken != null && captchaToken.isNotEmpty)
        'captcha_token': captchaToken,
    });
    final data = Map<String, dynamic>.from(body['data'] as Map);
    return OtpChallenge.fromJson(data);
  }

  Future<void> verifyLoginOtp(String challenge, String code) async {
    final body = await authed().post('/api/secure/login/verify-otp', {
      'challenge': challenge,
      'code': code,
    });
    await _applyAuthPayload(body);
  }

  Future<OtpChallenge> resendOtp(String challenge) async {
    final body = await authed().post('/api/secure/resend-otp', {
      'challenge': challenge,
    });
    final data = Map<String, dynamic>.from(body['data'] as Map);
    return OtpChallenge.fromJson(data);
  }

  Future<List<AuthQuestion>> forgotStart(
    String username,
    String? captchaToken,
  ) async {
    final body = await authed().post('/api/secure/forgot/start', {
      'username': username,
      if (captchaToken != null && captchaToken.isNotEmpty)
        'captcha_token': captchaToken,
    });
    final data = Map<String, dynamic>.from(body['data'] as Map);
    return (data['questions'] as List? ?? const [])
        .whereType<Map>()
        .map((e) => AuthQuestion.fromJson(Map<String, dynamic>.from(e)))
        .toList(growable: false);
  }

  Future<OtpChallenge> forgotAnswer({
    required String username,
    required int questionKey,
    required String answer,
    required String reEnterAnswer,
  }) async {
    final body = await authed().post('/api/secure/forgot/answer', {
      'username': username,
      'question_key': questionKey,
      'answer': answer,
      're_enter_answer': reEnterAnswer,
    });
    final data = Map<String, dynamic>.from(body['data'] as Map);
    return OtpChallenge.fromJson(data);
  }

  Future<ResetGrant> forgotVerifyOtp(String challenge, String code) async {
    final body = await authed().post('/api/secure/forgot/verify-otp', {
      'challenge': challenge,
      'code': code,
    });
    return ResetGrant.fromJson(Map<String, dynamic>.from(body['data'] as Map));
  }

  Future<void> changePassword(
    String resetToken,
    String password,
    String reEnterPassword,
  ) async {
    await authed().post('/api/secure/change-password', {
      'reset_token': resetToken,
      'password': password,
      're_enter_password': reEnterPassword,
    });
  }

  Future<void> refreshSession() async {
    final body = await authed().get('/api/secure/session');
    final data = Map<String, dynamic>.from(body['data'] as Map);
    _csrfToken = data['csrf_token'] as String?;
    idleTimeoutMinutes =
        (data['idle_timeout_minutes'] as num?)?.toInt() ?? idleTimeoutMinutes;
    final user = data['user'];
    if (user is Map) {
      _user = Map<String, dynamic>.from(user);
    }
    await _persist();
    notifyListeners();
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
    if (_token != null) {
      try {
        await authed().post('/api/secure/logout');
      } catch (_) {
        // The local session is cleared even when the server is unreachable;
        // the server row is still inside the idle timeout.
      }
    }
    _token = null;
    _csrfToken = null;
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
    _csrfToken = data['csrf_token'] as String?;
    idleTimeoutMinutes =
        (data['idle_timeout_minutes'] as num?)?.toInt() ?? idleTimeoutMinutes;
    _user = Map<String, dynamic>.from(data['user'] as Map);
    await _persist();
    notifyListeners();
  }
}
