// Thin REST client for the Flask API. Throws ApiException on errors.
// Student-readable: one helper per HTTP verb, JSON only (plus multipart).
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_config.dart';

class ApiException implements Exception {
  ApiException(this.message, this.status,
      {this.errors = const {},
      this.code,
      this.retryAfter,
      this.failedAttempts,
      this.maxAttempts,
      this.lockoutTier});
  final String message;
  final int status;

  /// Field-level messages from the JSON envelope's `errors` map (the server
  /// keys them by field, or by `fields[0].key` for a schema problem).
  final Map<String, String> errors;

  /// Stable machine code for a refusal (`requirements_incomplete`), when the
  /// server sends one.
  final String? code;

  /// Seconds until a lockout or IP block expires, when the server sends one.
  final int? retryAfter;

  /// Failed sign-in attempts so far, when the server reports them. Null for an
  /// unknown username, where there is no account to count against.
  final int? failedAttempts;

  /// Failures that trigger the first lockout (5).
  final int? maxAttempts;

  /// Which lockout tier is in force (1–3), once one has tripped.
  final int? lockoutTier;

  @override
  String toString() => 'ApiException($status): $message';
}

typedef TokenReader = String? Function();
typedef CsrfReader = String? Function();

/// One file in a multi-file upload.
class UploadPart {
  const UploadPart(this.field, this.bytes, this.filename);
  final String field;
  final List<int> bytes;
  final String filename;
}

class ApiClient {
  // Resolved per instance, so a server address changed on the sign-in
  // screen applies to every request made afterwards.
  ApiClient({String? baseUrl, TokenReader? tokenReader, CsrfReader? csrfReader})
      : baseUrl = baseUrl ?? resolvedApiBaseUrl,
        tokenReader = tokenReader ?? (() => null),
        csrfReader = csrfReader ?? (() => null);

  final String baseUrl;
  final TokenReader tokenReader;
  final CsrfReader csrfReader;

  Map<String, String> _headers({bool json = true}) {
    final headers = <String, String>{};
    if (json) headers['Content-Type'] = 'application/json';
    final token = tokenReader();
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    final csrf = csrfReader();
    if (csrf != null && csrf.isNotEmpty) {
      headers['X-CSRF-Token'] = csrf;
    }
    return headers;
  }

  dynamic _decode(http.Response res) {
    dynamic body;
    try {
      body = res.body.isEmpty ? {} : jsonDecode(res.body);
    } catch (_) {
      body = {};
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return body;
    final message = (body is Map && body['message'] is String)
        ? body['message'] as String
        : 'Request failed (${res.statusCode}).';
    final fields = <String, String>{};
    final rawErrors = body is Map ? body['errors'] : null;
    if (rawErrors is Map) {
      rawErrors.forEach((k, v) {
        if (v is String) fields['$k'] = v;
      });
    } else if (rawErrors is List) {
      for (final entry in rawErrors) {
        if (entry is Map &&
            entry['field'] is String &&
            entry['message'] is String) {
          fields[entry['field'] as String] = entry['message'] as String;
        }
      }
    }
    final rawCode = body is Map ? body['code'] : null;
    final rawRetry = body is Map ? body['retry_after'] : null;
    final rawFailed = body is Map ? body['failed_attempts'] : null;
    final rawMax = body is Map ? body['max_attempts'] : null;
    final rawTier = body is Map ? body['lockout_tier'] : null;
    throw ApiException(
      message,
      res.statusCode,
      errors: fields,
      code: rawCode is String ? rawCode : null,
      retryAfter: rawRetry is num ? rawRetry.toInt() : null,
      failedAttempts: rawFailed is num ? rawFailed.toInt() : null,
      maxAttempts: rawMax is num ? rawMax.toInt() : null,
      lockoutTier: rawTier is num ? rawTier.toInt() : null,
    );
  }

  Future<dynamic> get(String path, {Map<String, String>? query}) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final res = await http.get(uri, headers: _headers(json: false));
    return _decode(res);
  }

  Future<dynamic> post(String path, [Map<String, dynamic>? data]) async {
    final res = await http.post(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
      body: jsonEncode(data ?? {}),
    );
    return _decode(res);
  }

  Future<dynamic> put(String path, [Map<String, dynamic>? data]) async {
    final res = await http.put(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
      body: jsonEncode(data ?? {}),
    );
    return _decode(res);
  }

  Future<dynamic> patch(String path, [Map<String, dynamic>? data]) async {
    final res = await http.patch(
      Uri.parse('$baseUrl$path'),
      headers: _headers(),
      body: jsonEncode(data ?? {}),
    );
    return _decode(res);
  }

  Future<dynamic> upload(String path, String filePath, String field,
      {Map<String, String>? fields}) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'));
    final token = tokenReader();
    if (token != null && token.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $token';
    }
    final csrf = csrfReader();
    if (csrf != null && csrf.isNotEmpty) {
      req.headers['X-CSRF-Token'] = csrf;
    }
    if (fields != null) req.fields.addAll(fields);
    req.files.add(await http.MultipartFile.fromPath(field, filePath));
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    return _decode(res);
  }

  Future<dynamic> uploadBytes(
      String path, List<int> bytes, String filename, String field,
      {Map<String, String>? fields}) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'));
    final token = tokenReader();
    if (token != null && token.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $token';
    }
    final csrf = csrfReader();
    if (csrf != null && csrf.isNotEmpty) {
      req.headers['X-CSRF-Token'] = csrf;
    }
    if (fields != null) req.fields.addAll(fields);
    req.files.add(http.MultipartFile.fromBytes(field, bytes, filename: filename));
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    return _decode(res);
  }

  /// One multipart request carrying several files (identity evidence asks for
  /// up to four slots at once). The declared MIME type is deliberately absent:
  /// the server sniffs the bytes, so a client cannot label a PNG as a PDF.
  Future<dynamic> uploadMany(String path, List<UploadPart> parts,
      {Map<String, String>? fields}) async {
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl$path'));
    final token = tokenReader();
    if (token != null && token.isNotEmpty) {
      req.headers['Authorization'] = 'Bearer $token';
    }
    final csrf = csrfReader();
    if (csrf != null && csrf.isNotEmpty) {
      req.headers['X-CSRF-Token'] = csrf;
    }
    if (fields != null) req.fields.addAll(fields);
    for (final part in parts) {
      req.files.add(http.MultipartFile.fromBytes(part.field, part.bytes,
          filename: part.filename));
    }
    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    return _decode(res);
  }

  /// Authenticated file download (staff attachment review). Returns raw bytes;
  /// callers save them via `saveBytes` in `file_download.dart`.
  Future<List<int>> downloadBytes(String path) async {
    final res = await http.get(
      Uri.parse('$baseUrl$path'),
      headers: _headers(json: false),
    );
    if (res.statusCode >= 200 && res.statusCode < 300) return res.bodyBytes;
    dynamic body;
    try {
      body = res.body.isEmpty ? {} : jsonDecode(res.body);
    } catch (_) {
      body = {};
    }
    final message = (body is Map && body['message'] is String)
        ? body['message'] as String
        : 'Download failed (${res.statusCode}).';
    throw ApiException(message, res.statusCode);
  }
}
