import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// API base URL, set at build time:
/// web: `--dart-define=API_BASE_URL=/api/v1` (same origin through Caddy)
/// Android: `--dart-define=API_BASE_URL=https://PUBLIC_HOST/api/v1`
const _configuredBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:8080/api/v1',
);

Uri defaultBaseUri() {
  // A relative URL ("/api/v1") means "same server as the web page".
  return _configuredBaseUrl.startsWith('/')
      ? Uri.base.resolve(_configuredBaseUrl)
      : Uri.parse(_configuredBaseUrl);
}

/// Error returned by the API: `{ "message": "...", "errors": { "field": ["..."] } }`.
class ApiException implements Exception {
  ApiException(this.statusCode, this.message, [this.errors = const {}, this.body]);

  final int statusCode;
  final String message;
  final Map<String, List<String>> errors;

  /// The whole error response, e.g. the server's current version in a `409` sync conflict.
  final Map<String, dynamic>? body;

  bool get isConflict => statusCode == 409;

  bool get isUnauthenticated => statusCode == 401;
  bool get isNetworkError => statusCode == 0;

  /// First validation message for [field], if any.
  String? fieldError(String field) => errors[field]?.first;

  @override
  String toString() => 'ApiException($statusCode, $message)';
}

/// What the offline layer offers the client (implemented by `OfflineSync`).
abstract class OfflineSupport {
  /// Whether answers to GET [path] are kept for offline use.
  bool caches(String path);
  Map<String, dynamic>? cached(String key);
  void remember(String key, Map<String, dynamic> data);
  Future<void> enqueue(String path, Map<String, dynamic> body, {String method = 'POST'});
  List<Map<String, dynamic>> searchStudents(String query);

  /// Bodies of queued POSTs to [path], oldest first (records made on this phone, not yet on the server).
  List<Map<String, dynamic>> queuedBodies(String path);

  /// Anecdotes seen while online (list pages and opened ones), newest first.
  List<Map<String, dynamic>> recentAnecdotes();
  Future<void> clearData();

  /// On a forced sign-out (token expired or revoked): forget cached records but keep unsent ones.
  Future<void> clearCache();

  /// After a sign-in: drops unsent records of a different teacher, then remembers who owns the queue.
  Future<void> signedInAs(int userId);

  /// The last time the server answered this phone.
  DateTime? get lastContact;
}

/// Thin JSON client for the Anecnotes REST API.
class ApiClient {
  ApiClient({http.Client? httpClient, Uri? baseUri})
      : _http = httpClient ?? http.Client(),
        baseUri = baseUri ?? defaultBaseUri();

  final http.Client _http;
  http.Client get httpClient => _http;

  /// Changeable on Android, where the server address is typed in (the tunnel URL changes).
  Uri baseUri;
  String? token;

  /// Set by the offline layer on Android; null on the web.
  OfflineSupport? offline;

  /// False after a request could not reach the server; true after any answer.
  final online = ValueNotifier<bool>(true);

  /// Called after every answer from the server (the offline layer records the time).
  void Function()? onContact;

  /// Called when the server rejects the token (expired, revoked, account disabled).
  void Function()? onUnauthenticated;

  Future<Map<String, dynamic>> get(String path, {Map<String, String>? query}) async {
    final cache = offline != null && offline!.caches(path) ? offline : null;
    final key = query == null || query.isEmpty ? path : '$path?${(query.keys.toList()..sort()).map((k) => '$k=${query[k]}').join('&')}';
    try {
      final j = await _send('GET', path, query: query);
      cache?.remember(key, j);
      return j;
    } on ApiException catch (e) {
      final saved = e.isNetworkError ? cache?.cached(key) : null;
      if (saved == null) rethrow;
      return saved; // last answer seen while online
    }
  }

  /// POST that, when the server cannot be reached and offline mode is on, is queued for later and answered with
  /// [offlineResult] instead. Only for idempotent creates (the body carries a phone-generated id).
  Future<Map<String, dynamic>> postOrQueue(
    String path,
    Map<String, dynamic> body,
    Map<String, dynamic> Function() offlineResult,
  ) => sendOrQueue('POST', path, body, offlineResult);

  /// Like [postOrQueue] for any method. [offlineResult] may return null when there is nothing to show offline
  /// (then the network error is thrown and nothing is queued).
  ///
  /// [queuedExtras] are added only to the queued copy, e.g. the version an offline edit was based on.
  Future<Map<String, dynamic>> sendOrQueue(
    String method,
    String path,
    Map<String, dynamic> body,
    Map<String, dynamic>? Function() offlineResult, {
    Map<String, dynamic> queuedExtras = const {},
  }) async {
    try {
      return await send(method, path, body);
    } on ApiException catch (e) {
      if (!e.isNetworkError || offline == null) rethrow;
      final result = offlineResult();
      if (result == null) rethrow;
      await offline!.enqueue(path, {...body, ...queuedExtras}, method: method);
      return result;
    }
  }

  /// Any request with a JSON body (used by offline sync to replay the queue).
  Future<Map<String, dynamic>> send(String method, String path, Map<String, dynamic> body) =>
      _send(method, path, body: body);

  Future<Map<String, dynamic>> post(String path, [Map<String, dynamic>? body]) =>
      _send('POST', path, body: body);

  Future<Map<String, dynamic>> patch(String path, Map<String, dynamic> body) =>
      _send('PATCH', path, body: body);

  Future<Map<String, dynamic>> put(String path, Map<String, dynamic> body) => _send('PUT', path, body: body);

  Future<void> delete(String path) => _send('DELETE', path);

  Uri _uri(String path, Map<String, String>? query) {
    final base = baseUri.toString().replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$base$path');
    return query == null || query.isEmpty ? uri : uri.replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, dynamic>? body,
  }) async {
    final request = http.Request(method, _uri(path, query))
      ..headers.addAll({
        'Accept': 'application/json',
        if (body != null) 'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      });
    if (body != null) request.body = jsonEncode(body);
    return _dispatch(request);
  }

  /// Sends a multipart form with one file, e.g. an SF1 workbook.
  Future<Map<String, dynamic>> upload(
    String path, {
    required String field,
    required List<int> bytes,
    required String filename,
    Map<String, String> fields = const {},
  }) {
    final request = http.MultipartRequest('POST', _uri(path, null))
      ..headers.addAll({
        'Accept': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      })
      ..fields.addAll(fields)
      ..files.add(http.MultipartFile.fromBytes(field, bytes, filename: filename));
    return _dispatch(request, timeout: const Duration(seconds: 60));
  }

  Future<Map<String, dynamic>> _dispatch(http.BaseRequest request, {Duration timeout = const Duration(seconds: 20)}) async {
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _http.send(request).timeout(timeout),
      );
    } catch (_) {
      online.value = false;
      throw ApiException(0, 'Cannot reach the server. Check your connection and try again.');
    }
    online.value = true;
    onContact?.call();

    final decoded = response.body.isEmpty ? null : _tryDecode(response.body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return decoded is Map<String, dynamic> ? decoded : <String, dynamic>{};
    }

    final map = decoded is Map<String, dynamic> ? decoded : const <String, dynamic>{};
    final errors = <String, List<String>>{};
    if (map['errors'] is Map) {
      (map['errors'] as Map).forEach((k, v) {
        errors['$k'] = (v as List).map((e) => '$e').toList();
      });
    }
    final error = ApiException(
      response.statusCode,
      (map['message'] as String?) ?? 'Something went wrong (HTTP ${response.statusCode}).',
      errors,
      map,
    );
    if (error.isUnauthenticated && token != null) onUnauthenticated?.call();
    throw error;
  }

  Object? _tryDecode(String body) {
    try {
      return jsonDecode(body);
    } catch (_) {
      return null;
    }
  }
}
