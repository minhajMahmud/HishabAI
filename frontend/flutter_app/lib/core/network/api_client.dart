import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'session_store_io.dart'
    if (dart.library.js_interop) 'session_store_web.dart';

/// Backend base URL, set at build time: `flutter run --dart-define=API_BASE_URL=https://api.example.com`.
/// Empty means no backend: the app keeps its local mock/demo implementations.
const apiBaseUrl = String.fromEnvironment('API_BASE_URL');

/// Error from the backend (SRS error ID) or from the network (ERR-SYNC-002).
class ApiException implements Exception {
  const ApiException(this.errorId, this.statusCode);

  final String errorId;
  final int statusCode;

  @override
  String toString() => 'ApiException($errorId, $statusCode)';
}

/// JSON-over-HTTPS client on `package:http`, so it works in the browser as well as on devices (ADR-011). The access token lives in memory;
/// with [persistSession] the refresh token is also stored, so a reload or restart resumes the session ([resumeSession]).
class ApiClient {
  ApiClient(
    String baseUrl, {
    http.Client? httpClient,
    this.persistSession = false,
  }) // Uri.base: in the browser `API_BASE_URL=/` means "the server this page came from" (LAN mode).
  : _base = Uri.base.resolve(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/'),
       _http = httpClient ?? http.Client();

  final Uri _base;
  final http.Client _http;
  final bool persistSession;
  String? _accessToken;
  String? _refreshToken;

  /// Called when the server ends the session (logout elsewhere, inactivity, password reset).
  void Function()? onSessionExpired;

  bool get hasSession => _accessToken != null;

  void setSession(Map<String, dynamic> session) {
    _accessToken = session['access_token'] as String?;
    _refreshToken = session['refresh_token'] as String?;
    _store(_refreshToken);
  }

  void clearSession() {
    _accessToken = _refreshToken = null;
    _store(null);
  }

  // Storage failure only costs a re-login after reload, so it never breaks the request.
  void _store(String? token) {
    if (persistSession) writeRefreshToken(token).catchError((_) {});
  }

  /// Resumes the stored session after a reload or restart; null when there is none,
  /// the server ended it (token removed) or the server is unreachable (token kept for next time).
  Future<Map<String, dynamic>?> resumeSession() async {
    if (!persistSession) return null;
    try {
      _refreshToken = await readRefreshToken();
    } catch (_) {
      return null;
    }
    if (_refreshToken == null) return null;
    try {
      final session = ((await _send(
        'POST',
        '/auth/refresh',
        body: {'refresh_token': _refreshToken},
        retry: false,
      )) as Map).cast<String, dynamic>();
      setSession(session);
      return session;
    } on ApiException catch (e) {
      if (e.statusCode == 0) {
        _refreshToken = null;
      } else {
        clearSession();
      }
      return null;
    }
  }

  Future<dynamic> get(String path, {Map<String, String>? query}) =>
      _send('GET', path, query: query);

  Future<dynamic> post(String path, [Object? body, Duration? timeout]) =>
      _send('POST', path, body: body, timeout: timeout);

  Future<dynamic> put(String path, Object? body) =>
      _send('PUT', path, body: body);

  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<dynamic> patch(String path, Object? body) =>
      _send('PATCH', path, body: body);

  /// URL-encoded form post, for endpoints that take Form fields (e.g. typed text instead of audio).
  Future<dynamic> postForm(String path, Map<String, String> fields) => _send(
    'POST',
    path,
    rawBody: utf8.encode(Uri(queryParameters: fields).query),
    contentType: 'application/x-www-form-urlencoded',
  );

  /// Multipart upload of one file field (invoice images, audio).
  Future<dynamic> upload(
    String path,
    String field,
    File file,
    String contentType, {
    Duration timeout = const Duration(minutes: 4),
  }) async {
    final name = file.uri.pathSegments.last.replaceAll('"', '');
    return uploadBytes(
      path,
      field,
      await file.readAsBytes(),
      name,
      contentType,
      timeout: timeout,
    );
  }

  /// Platform-safe multipart upload from raw bytes (works on Web, Mobile, and Desktop).
  Future<dynamic> uploadBytes(
    String path,
    String field,
    List<int> fileBytes,
    String filename,
    String contentType, {
    Duration timeout = const Duration(minutes: 4),
  }) async {
    final boundary = 'hishab-${DateTime.now().microsecondsSinceEpoch}';
    final safeName = filename.replaceAll('"', '');
    final body = BytesBuilder()
      ..add(utf8.encode('--$boundary\r\n'))
      ..add(
        utf8.encode(
          'Content-Disposition: form-data; name="$field"; filename="$safeName"\r\n',
        ),
      )
      ..add(utf8.encode('Content-Type: $contentType\r\n\r\n'))
      ..add(fileBytes)
      ..add(utf8.encode('\r\n--$boundary--\r\n'));
    return _send(
      'POST',
      path,
      rawBody: body.takeBytes(),
      contentType: 'multipart/form-data; boundary=$boundary',
      timeout: timeout,
    );
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    List<int>? rawBody,
    String contentType = 'application/json',
    Map<String, String>? query,
    Duration? timeout,
    bool retry = true,
  }) async {
    final uri = _base
        .resolve('api/v1${path.startsWith('/') ? path : '/$path'}')
        .replace(queryParameters: query);
    late final int status;
    late final String text;
    try {
      final request = http.Request(method, uri)
        ..headers['accept'] = 'application/json';
      if (_accessToken != null) {
        request.headers['authorization'] = 'Bearer $_accessToken';
      }
      final bytes =
          rawBody ?? (body == null ? null : utf8.encode(jsonEncode(body)));
      if (bytes != null) {
        request.headers['content-type'] = contentType;
        request.bodyBytes = bytes;
      }
      final response = await http.Response.fromStream(
        await _http.send(request),
      ).timeout(timeout ?? const Duration(seconds: 30));
      status = response.statusCode;
      text = utf8.decode(response.bodyBytes);
    } on http.ClientException {
      // Covers offline, DNS, TLS and CORS failures on every platform.
      throw const ApiException('ERR-SYNC-002', 0);
    } on TimeoutException {
      throw const ApiException('ERR-SYNC-002', 0);
    }
    final decoded = text.isEmpty ? null : jsonDecode(text);
    if (status < 400) return decoded;
    final errorId = decoded is Map && decoded['error'] is Map
        ? decoded['error']['id'] as String? ?? 'ERR-SEC-005'
        : 'ERR-SEC-005';
    if (status == 401 &&
        errorId == 'ERR-SEC-001' &&
        !path.startsWith('/auth/')) {
      if (retry && await _refresh()) {
        return _send(
          method,
          path,
          body: body,
          rawBody: rawBody,
          contentType: contentType,
          query: query,
          timeout: timeout,
          retry: false,
        );
      }
      clearSession();
      onSessionExpired?.call();
    }
    throw ApiException(errorId, status);
  }

  Future<bool>? _refreshing;

  // One refresh at a time: the server rotates the refresh token, so a second parallel refresh with the
  // same token is refused and would log the user out (sync upload + download both hitting an expired token).
  Future<bool> _refresh() =>
      _refreshing ??= _refreshOnce().whenComplete(() => _refreshing = null);

  Future<bool> _refreshOnce() async {
    final token = _refreshToken;
    if (token == null) return false;
    try {
      final session = await _send(
        'POST',
        '/auth/refresh',
        body: {'refresh_token': token},
        retry: false,
      );
      setSession((session as Map).cast<String, dynamic>());
      return true;
    } on ApiException {
      return false;
    }
  }
}
